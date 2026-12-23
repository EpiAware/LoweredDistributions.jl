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
        0 < occurrence <= 1 || throw(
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
function EpiAwareADTools.primal_distribution(d::PhaseTypeDist)
    pt = PhaseType(primal(d.pt.α), primal(d.pt.S))
    return PhaseTypeDist(pt, primal(d.occurrence))
end

function Base.show(io::IO, d::PhaseTypeDist)
    print(io, "PhaseTypeDist(", length(d.pt.α), " phases)")
    return nothing
end

function Distributions.pdf(d::PhaseTypeDist, t::Real)
    (t < 0 || t == Inf) && return zero(float(t))
    E = matrix_exp(d.pt.S .* t)
    return d.occurrence * sum(d.pt.α .* (E * _exits(d.pt.S)))
end

# Taken in log space so the right tail, where the density underflows, stays
# finite.
function Distributions.logpdf(d::PhaseTypeDist, t::Real)
    (t < 0 || t == Inf) && return oftype(float(t), -Inf)
    E, logscale = matrix_exp_scaled(d.pt.S .* t)
    dens = sum(d.pt.α .* (E * _exits(d.pt.S)))
    return log(d.occurrence) + log(dens) + logscale
end

function Distributions.ccdf(d::PhaseTypeDist, t::Real)
    t < 0 && return one(float(t))
    t == Inf && return one(d.occurrence) - d.occurrence
    surv = d.pt.α .* matrix_exp(d.pt.S .* t)
    return one(d.occurrence) - d.occurrence + d.occurrence * sum(surv)
end

# The log survival is taken in log space where the event is certain, so the
# right tail stays finite.
function Distributions.logccdf(d::PhaseTypeDist, t::Real)
    t < 0 && return zero(float(t))
    t == Inf && return log1p(-d.occurrence)
    d.occurrence < 1 && return log(Distributions.ccdf(d, t))
    E, logscale = matrix_exp_scaled(d.pt.S .* t)
    return log(sum(d.pt.α .* vec(sum(E; dims = 2)))) + logscale
end

# `1 - ccdf` would lose the left tail, and so does `-(exp(S t) - I)` when the
# cdf is small against its largest term. A small cdf is therefore summed over
# the number of jumps, where every term is positive.
function Distributions.cdf(d::PhaseTypeDist, t::Real)
    t < 0 && return zero(float(t))
    t == Inf && return float(d.occurrence)
    pt = d.pt
    jumps = maximum(-pt.S[i, i] for i in eachindex(pt.α)) * t
    jumps <= 1 && return d.occurrence * _phase_cdf_series(pt, t)
    value = -sum(pt.α .* matrix_expm1(pt.S .* t))
    if value < 1.0e-3 && jumps <= 500
        value = _phase_cdf_series(pt, t)
    end
    return d.occurrence * value
end

# Watch the chain at the ticks of a Poisson clock of rate `q`, its fastest exit
# rate: `P(T <= t) = Σ_k P(k ticks by t) P(absorbed within k ticks)`.
function _phase_cdf_series(pt::PhaseType, t::Real)
    q = maximum(-pt.S[i, i] for i in eachindex(pt.α))
    w = _exits(pt.S) ./ q
    ticks = exp(-q * t)
    absorbed = zero(sum(pt.α .* w))
    total = zero(ticks * absorbed)
    phases = length(pt.α)
    for k in 1:(phases + 2000)
        ticks = ticks * (q * t) / k
        absorbed += sum(pt.α .* w)
        total += ticks * absorbed
        k > max(phases, q * t) && ticks <= eps(Float64) * total && break
        w = w + pt.S * w ./ q
    end
    return total
end

# The cdf only reaches the probability that the event occurs in the limit.
function Distributions.quantile(d::PhaseTypeDist, u::Real)
    d.occurrence <= u <= 1 && return Inf
    return _bisect_quantile(d, u, Statistics.mean(d))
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

# Moments from the fundamental matrix: `m1 = α' (-S)^-1 1` and
# `m2 = 2 α' (-S)^-2 1`. The dense solve is confined here — the named-family
# branches of `lowering_to_distribution` never reach it.
function _phase_moments(pt::PhaseType)
    N = -pt.S
    ones_v = ones(eltype(pt.S), length(pt.α))
    m1v = _solve(N, ones_v)
    m1 = sum(pt.α .* m1v)
    m2 = 2 * sum(pt.α .* _solve(N, m1v))
    return m1, m2 - m1^2
end

Statistics.mean(d::PhaseTypeDist) = first(_phase_moments(d.pt))
Statistics.var(d::PhaseTypeDist) = last(_phase_moments(d.pt))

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
    return k == 1 ? Exponential(inv(first(rates))) :
        Gamma(k, inv(first(rates)))
end

function lowering_to_distribution(c::Coxian)
    length(c.rates) == 1 && return Exponential(inv(first(c.rates)))
    return _certain(PhaseType(c))
end

function lowering_to_distribution(p::PhaseType)
    length(p.α) == 1 && return Exponential(inv(-only(p.S)))
    return _certain(p)
end

function lowering_to_distribution(m::CTMC)
    sink = state_index(m, :noevent)
    sink === nothing && return lowering_to_distribution(PhaseType(m))
    pt, occurrence = _split_noevent(m)
    occurrence ≈ 1 && return lowering_to_distribution(pt)
    return PhaseTypeDist(pt, occurrence)
end

function lowering_to_distribution(l::AbstractLowering, ::Type{F}) where
    {F <: Distribution}
    d = lowering_to_distribution(l)
    return _from_moments(F, mean(d), var(d))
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
