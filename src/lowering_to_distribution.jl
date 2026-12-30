# The return path: a lowering back to a `Distributions.Distribution`.
#
# `lower` is many-to-one. It keeps a delay's mean and squared coefficient of
# variation and discards everything else, including which family the delay came
# from, so the family cannot be recovered from a lowering alone. Two verbs would
# be one too many for that: the single `lowering_to_distribution` recovers the
# lowering's own law exactly, and naming a target family as a second argument is
# the explicit request to project onto it.

@doc """
A phase-type law as a `Distributions.Distribution`.

Wraps a [`PhaseType`](@ref)'s `(α, S)` so a lowering can be sampled and
evaluated directly. The density is `α' exp(S t) s`, where `s = -S 1` collects
the per-phase exit rates, and the survival is `α' exp(S t) 1`.

Returned by [`lowering_to_distribution`](@ref) whenever the lowering's law has
no named `Distributions.jl` family. A homogeneous chain comes back as a `Gamma`
and a single phase as an `Exponential` instead, since those names are exact.

# Fields

  - `pt`: the [`PhaseType`](@ref) of the delay given that the event occurs.
  - `occurrence`: the probability that the event occurs. Below one the law is
    defective: `cdf(d, Inf)` is `occurrence`, `rand` returns `missing` with the
    remaining probability, and `mean` and `var` are conditional on occurrence.

# See also

  - [`lowering_to_distribution`](@ref): the verb that returns this.
"""
struct PhaseTypeDist{P <: PhaseType, T <: Real} <:
    ContinuousUnivariateDistribution
    "The phase-type representation of the delay, given that the event occurs."
    pt::P
    "The probability that the event occurs at all; below one for a " *
        "defective law."
    occurrence::T

    function PhaseTypeDist(
            pt::P, occurrence::T
        ) where {P <: PhaseType, T <: Real}
        0 < primal(occurrence) <= 1 || throw(
            ArgumentError(
                "the occurrence probability must be in (0, 1]; got $occurrence"
            )
        )
        return new{P, T}(pt, occurrence)
    end
end

# A law that certainly occurs: the phase type with no defective mass.
_certain(pt::PhaseType) = PhaseTypeDist(pt, one(eltype(pt.α)))

Base.minimum(::PhaseTypeDist) = 0.0
Base.maximum(::PhaseTypeDist) = Inf
Distributions.insupport(::PhaseTypeDist, x::Real) = x >= 0

function Distributions.namedparams(d::PhaseTypeDist)
    return (; d.pt.α, d.pt.S, d.occurrence)
end
function Distributions.partype(d::PhaseTypeDist)
    return promote_type(map(eltype, Distributions.params(d))...)
end
function EpiAwareADTools.map_params(g::G, d::PhaseTypeDist) where {G}
    pt = PhaseType(map(g, d.pt.α), map(g, d.pt.S))
    return PhaseTypeDist(pt, g(d.occurrence))
end

function Base.show(io::IO, d::PhaseTypeDist)
    print(io, "PhaseTypeDist(", length(d.pt.α), " phases)")
    return nothing
end

# The quantile of a law on `t ≥ 0`. The search is on plain numbers, and one
# Newton step from its answer gives the derivative of the cdf's inverse.
function _bisect_quantile(d, u::Real, start::Real)
    0 <= u <= 1 || throw(DomainError(u, "the probability must be in [0, 1]"))
    u == 0 && return 0.0
    u == 1 && return Inf
    x = _quantile_root(Distributions.partype(d), d, u, primal(start))
    density = Distributions.pdf(d, x)
    return density > 0 ? x - (Distributions.cdf(d, x) - u) / density :
        oftype(density, x)
end

# Invert the cdf by bisection, doubling the upper bracket from `start` until it
# holds `u`. The number type of the law's parameters is an argument so that the
# ReverseDiff extension can record the search on its tape.
function _quantile_root(::Type, d, u::Real, start::Real)
    lo, hi = 0.0, float(start)
    while Distributions.cdf(d, hi) < u
        hi *= 2
    end
    for _ in 1:100
        mid = (lo + hi) / 2
        Distributions.cdf(d, mid) < u ? (lo = mid) : (hi = mid)
        hi - lo <= 1.0e-12 * hi && break
    end
    return (lo + hi) / 2
end

# Sample by walking the phases: draw a start from `α`, hold an exponential time
# in each phase, and jump until the exit competes successfully.
function Base.rand(rng::AbstractRNG, d::PhaseTypeDist)
    rand(rng) < d.occurrence || return missing
    pt = d.pt
    k = length(pt.α)
    phase = rand(rng, Distributions.Categorical(collect(pt.α ./ sum(pt.α))))
    total = 0.0
    while true
        rate = -pt.S[phase, phase]
        rate > 0 || return total
        total += randexp(rng) / rate
        weights = [i == phase ? 0.0 : max(pt.S[phase, i], 0.0) for i in 1:k]
        moved = sum(weights)
        rand(rng) * rate >= moved && return total
        phase = rand(rng, Distributions.Categorical(weights ./ moved))
    end
    return
end

# Several draws of an event that may not happen can hold `missing`.
function Base.rand(rng::AbstractRNG, d::PhaseTypeDist, dims::Dims)
    T = d.occurrence < 1 ? Union{Missing, Float64} : Float64
    return T[rand(rng, d) for _ in CartesianIndices(dims)]
end

@doc """
    lowering_to_distribution(l)
    lowering_to_distribution(l, ::Type{F})

Map a lowering back to a `Distributions.Distribution`.

The one-argument form returns the lowering's own law, exactly. A homogeneous
[`ErlangChain`](@ref) is a `Gamma`, a single phase an `Exponential`, and
anything else a [`PhaseTypeDist`](@ref), whose density is closed form.

The two-argument form projects onto the named family `F` by matching the first
two moments. This is the only way back to the family a delay started as:
[`lower`](@ref) keeps a delay's mean and squared coefficient of variation and
nothing else, so `lower(LogNormal(0, 0.5))` and a moment-matched `Gamma` land on
the same chain and the family cannot be read back from it.
A lowering whose event may not happen has no such projection, and is an error.

The one-argument form reads a chain whose event may not happen as the delay given that it does, with the chance that it does.
When there are several ways to the event and one has a chance of exactly zero, the slope in that chance is finite but not exact.

!!! note "The round trip is not the identity"
    `lower` quantises the phase count to `k = round(1 / c²)` when `c² <= 1`, so
    the recovered variance sits on the `1 / k` grid while the mean stays exact.
    `lowering_to_distribution(lower(d), F) == d` does not hold in general.
    For a positive-support two-moment family (`Gamma`, `LogNormal`),
    `lower(lowering_to_distribution(lower(d), F))` is the same chain as
    `lower(d)` up to floating point.

# Arguments

  - `l`: the lowering to read back.
  - `F`: a distribution family to project onto. `Exponential`, `Gamma`,
    `LogNormal` and `Normal` invert their moments in closed form; another
    family throws an `ArgumentError`.

# Examples

```jldoctest
julia> using LoweredDistributions, Distributions

julia> using LoweredDistributions: lowering_to_distribution

julia> d = lowering_to_distribution(lower(Gamma(3.0, 1.5)));

julia> d isa Gamma
true

julia> lowering_to_distribution(lower(Exponential(2.0))) isa Exponential
true

julia> lowering_to_distribution(lower(Gamma(0.5, 1.0))) isa LoweredDistributions.PhaseTypeDist
true

julia> lowering_to_distribution(lower(LogNormal(0.0, 0.5)), LogNormal) isa LogNormal
true
```

# See also

  - [`lower`](@ref): the forward direction this reads back.
  - [`PhaseTypeDist`](@ref): the return type when the law has no family name.
"""
function lowering_to_distribution end

# A chain whose stages all share one rate is exactly Gamma(total, 1 / rate).
function lowering_to_distribution(e::ErlangChain)
    rates = [s.rate for s in e.stages]
    k = sum(s.stages for s in e.stages)
    allequal(rates) || return _certain(PhaseType(e))
    stay = _mean_stay(first(rates))
    return k == 1 ? Exponential(stay) : Gamma(k, stay)
end

function lowering_to_distribution(c::Coxian)
    length(c.rates) == 1 && return Exponential(_mean_stay(first(c.rates)))
    return _certain(PhaseType(c))
end

function lowering_to_distribution(p::PhaseType)
    length(p.α) == 1 && return Exponential(_mean_stay(-only(p.S)))
    return _certain(p)
end

# A chain of two states has one phase, and any other chain with one time has
# more, or may miss its event. The type of the law is then known from the type
# of the chain, which Enzyme needs.
function lowering_to_distribution(m::CTMC)
    state_index(m, :noevent) === nothing && return _certain(PhaseType(m))
    return PhaseTypeDist(_split_noevent(m)...)
end
function lowering_to_distribution(m::CTMC{<:NTuple{2, Symbol}})
    state_index(m, :noevent) === nothing || _throw_never_occurs()
    return Exponential(_mean_stay(-only(PhaseType(m).S)))
end

function lowering_to_distribution(l::AbstractLowering, ::Type{F}) where
    {F <: Distribution}
    return _from_moments(F, _delay_moments(l)...)
end

# The mean and variance of a lowering's law. They are read without
# `lowering_to_distribution(l)`, whose type depends on the values of `l`: Enzyme
# cannot differentiate through that.
function _delay_moments(l::AbstractLowering)
    d = lowering_to_distribution(l)
    return mean(d), var(d)
end
_delay_moments(p::PhaseType) = _stage_moments(_certain(p))
_delay_moments(l::AbstractChainTrick) = _delay_moments(PhaseType(l))
function _delay_moments(e::ErlangChain)
    return sum(s -> s.stages / s.rate, e.stages),
        sum(s -> s.stages / s.rate^2, e.stages)
end
function _delay_moments(m::CTMC)
    state_index(m, :noevent) === nothing || throw(
        ArgumentError(
            "the event may not happen, which a named family cannot say; use " *
                "`lowering_to_distribution(l)`"
        )
    )
    return _delay_moments(PhaseType(m))
end

@doc """
    _from_moments(::Type{F}, m, v)

Return the member of family `F` with mean `m` and variance `v`.

Closed form for the families whose two moments identify them uniquely.
"""
function _from_moments(::Type{F}, m, v) where {F <: Distribution}
    throw(
        ArgumentError(
            "no closed-form moment inversion for $F; use Exponential, Gamma, " *
                "LogNormal or Normal"
        )
    )
end

_from_moments(::Type{Exponential}, m, _) = Exponential(m)
_from_moments(::Type{Gamma}, m, v) = Gamma(m^2 / v, v / m)
_from_moments(::Type{Normal}, m, v) = Normal(m, sqrt(v))

function _from_moments(::Type{LogNormal}, m, v)
    σ² = log1p(v / m^2)
    return LogNormal(log(m) - σ² / 2, sqrt(σ²))
end
