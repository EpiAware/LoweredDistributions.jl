# Linear-chain trick: an Erlang(k, θ) (integer-shape Gamma) delay is k
# Exponential(θ) sub-stages in series, each leaving at rate 1/θ; an
# Exponential(θ) is the k = 1 case. `compartment_stages` reads that
# `(rate, stages)` structure off a single leaf distribution.

@doc raw"""
A single Erlang stage of a linear-chain delay representation.

An Erlang(``k``, ``\theta``) delay is `stages = k` Exponential sub-compartments
in series, each leaving at `rate = 1/\theta`. An Exponential(``\theta``) delay
is the `stages = 1` case. The mean dwell time is `stages / rate`; `name` records
which step of a chain the stage came from (`:delay` for a single leaf).

# See also

  - [`compartment_stages`](@ref): builds these from a delay.
  - [`ErlangChain`](@ref): the [`AbstractChainTrick`](@ref) wrapping a vector of
    these.
"""
struct ChainStage{T <: Real}
    "Step name this stage was extracted from."
    name::Symbol
    "Per-stage exit rate ``1/\\theta``."
    rate::T
    "Number of Exponential sub-compartments ``k``."
    stages::Int

    function ChainStage(name::Symbol, rate::T, stages::Int) where {T <: Real}
        rate > 0 || _throw_bad_rate(rate)
        return new{T}(name, rate, stages)
    end
end

@noinline function _throw_bad_rate(rate)
    throw(ArgumentError("the rate of a stage must be positive; got $rate"))
end

# A step of a fit can try a delay so long or so short that its rate rounds to
# zero or overflows. The person who writes a rate of zero has made a mistake,
# but the fit needs a score, so a rate worked out from a delay stays between two
# limits that leave room to add, divide and square it.
_in_range(rate::Real) = _chosen_again(typeof(float(rate)), _held_in_range, rate)
function _held_in_range(rate::Real)
    x = float(primal(rate))
    x >= 0 || _throw_bad_rate(rate)
    slowest, fastest = _rate_limits(typeof(x))
    # At a limit the rate no longer moves with the delay.
    x < slowest && return oftype(float(rate), slowest)
    x > fastest && return oftype(float(rate), fastest)
    return float(rate)
end
_rate_limits(::Type{Float64}) = (1.0e-100, 1.0e100)
_rate_limits(::Type{T}) where {T} =
    (cbrt(floatmin(T)), cbrt(floatmax(T)))

# Zero for a rate at the lower limit, or a little above it. A law takes such a
# stage to never end, so a time after it has a log density of `-Inf`.
_or_never(rate::Real) = _is_never(rate) ? zero(rate) : rate
function _is_never(rate::Real)
    x = float(primal(rate))
    return abs(x) <= 1000 * first(_rate_limits(typeof(x)))
end

# The mean time in a stage, which is `Inf` for one that never ends.
_mean_stay(rate::Real) =
    _is_never(rate) ? oftype(float(rate), Inf) : inv(rate)

function Base.show(io::IO, s::ChainStage)
    print(
        io, "ChainStage(", s.name, ": ", s.stages,
        s.stages == 1 ? " stage @ rate " : " stages @ rate ",
        round(s.rate; digits = 4), ")"
    )
    return nothing
end

# The most stages a delay is written out in unless more are asked for. A dense
# matrix of them takes 8 MB, and one of a million takes all the memory there is.
const _MAX_STAGES = 1_000

# `n` as a whole number of stages. A sampler can try a delay so narrow that the
# number is past the largest `Int`.
function _stage_count(n::Real)
    n < 2.0^62 || _throw_many_stages(n, _MAX_STAGES)
    return round(Int, n)
end
function _check_stages(k::Integer, limit::Integer)
    k <= limit || _throw_many_stages(k, limit)
    return nothing
end
@noinline function _throw_many_stages(k, limit)
    throw(
        ArgumentError(
            "a delay this narrow needs $k stages, above the limit of " *
                "$limit. Fix a smaller number with " *
                "`lower(dist, PhaseType; phases = k)`, or, when the spread " *
                "is being fitted, keep it away from zero. `max_phases` " *
                "raises the limit, but the matrix has a row and a column " *
                "for each stage"
        )
    )
end

# Round an integer-valued float (within tolerance) to an Int, else error: the
# Erlang shape must be a whole number for an exact linear chain.
function _erlang_shape(shape::Real)
    k = _stage_count(shape)
    isapprox(shape, k; atol = 1.0e-8) || throw(
        ArgumentError(
            "the linear chain trick is exact only for Exponential or Erlang " *
                "(integer-shape Gamma) delays; got shape = $shape " *
                "(non-integer). " *
                "Use `moment_match = true`, or `lower`, for general delays."
        )
    )
    k >= 1 || throw(ArgumentError("Erlang shape must be ≥ 1, got $shape"))
    return k
end

# Map a single leaf distribution to its `(rate, stages)`. Any other family is
# not exactly representable as a finite linear chain.
_leaf_stage(d::Exponential) = (rate = _in_range(inv(scale(d))), stages = 1)

function _leaf_stage(d::Gamma)
    k = _erlang_shape(shape(d))
    return (rate = _in_range(inv(scale(d))), stages = k)
end

function _leaf_stage(d)
    throw(
        ArgumentError(
            "the linear chain trick needs an Exponential or Erlang " *
                "(integer-shape Gamma) leaf; got $(typeof(d)). Pass " *
                "`moment_match = true` to lower it to the nearest Erlang " *
                "chain, or " *
                "use `lower` for an over-dispersed (c² > 1) delay."
        )
    )
end

# `mean`/`var` have no distribution-agnostic fallback to rely on: Statistics
# also defines a fully generic `mean(itr)`/`var(itr)` for *any* argument, so
# `applicable(mean, d)` is always true and cannot tell a distribution with a
# real `mean` method from one without. Without a distribution-specific method,
# that generic fallback tries to `iterate(d)`, which a `Distribution` does not
# support, and dies with a `MethodError` naming `iterate` — a symptom, not a
# reason. Catching the `MethodError` here and naming the actual reason keeps
# that internal detail out of the caller's error.
# A wrapper such as censoring has no moments of its own, and lowering it would
# silently change the delay, so the error names the fix instead.
const _NO_MOMENTS_HINT = "A wrapper such as interval censoring has no " *
    "moments: lower the underlying delay (for example `get_dist(d)`) instead."

# Guard against scalars, arrays, and already-lowered objects before calling
# `mean`/`var` (arrays and numbers implement `Statistics.mean`, so without
# this check they would silently enter moment matching).
function _check_distribution_input(d, caller::String)
    d isa AbstractLowering && throw(
        ArgumentError(
            "$(typeof(d)) is already an AbstractLowering; $caller expects a " *
                "distribution-shaped object."
        )
    )
    (d isa Number || d isa AbstractArray) && throw(
        ArgumentError(
            "$caller expects a distribution-shaped object, not $(typeof(d))."
        )
    )
    d isa Distributions.DiscreteUnivariateDistribution && throw(
        ArgumentError(
            "$caller needs a continuous delay, not the discrete " *
                "$(typeof(d)); lower the continuous delay behind it."
        )
    )
    return nothing
end

# Checked once the moments are read, so a law without moments reports that. A
# tree with several events has no single support to check.
_check_not_negative(d, ::String) = nothing
function _check_not_negative(
        d::ContinuousUnivariateDistribution, caller::String
    )
    minimum(d) < 0 && throw(
        ArgumentError(
            "$caller needs a delay, which cannot be negative, and " *
                "$(typeof(d)) can be. Use a positive family with the same " *
                "mean and variance, such as a Gamma."
        )
    )
    return nothing
end

function _read_mean(d, caller::String)
    try
        return mean(d)
    catch e
        e isa MethodError || rethrow()
        throw(
            ArgumentError(
                "$caller needs a distribution with a defined mean; " *
                    "$(typeof(d)) does not define one. " *
                    _NO_MOMENTS_HINT
            )
        )
    end
end

function _read_moments(d, caller::String)
    try
        return mean(d), var(d)
    catch e
        e isa MethodError || rethrow()
        throw(
            ArgumentError(
                "$caller needs a distribution with a defined mean and " *
                    "variance; $(typeof(d)) does not define both. " *
                    _NO_MOMENTS_HINT
            )
        )
    end
end

# Lower any leaf to its nearest Erlang `(rate, stages)` by matching the first
# two moments. `lower` is the single adaptive-fit entry point that calls
# here for the under/exactly-dispersed (c² ≤ 1) branch; it throws for
# over-dispersed delays (c² > 1, no Erlang chain matches both moments) rather
# than duplicating that fit — see [`lower`](@ref) for the c² > 1 case.
function _moment_stage(d)
    m, scv = _two_moments(d, "moment matching")
    scv <= 1 || throw(
        ArgumentError(
            "moment matching to an Erlang chain needs squared coefficient of " *
                "variation ≤ 1 (under-dispersed); got " *
                "$(round(scv; digits = 3)) for " *
                "$(typeof(d)). Use `lower` for an over-dispersed delay."
        )
    )
    k = _fit_stages(scv)
    return (rate = _in_range(k / m), stages = k)
end

_is_erlang_shape(::Exponential) = true
_is_erlang_shape(d::Gamma) = isapprox(shape(d), round(shape(d)); atol = 1.0e-8)
_is_erlang_shape(_) = false

# Pick the `(rate, stages)` for one leaf. The exact Exp/Erlang fast path is
# always tried first, so `moment_match` only changes behaviour when the exact
# lowering would reject.
function _stage(d, moment_match::Bool)
    moment_match || return _leaf_stage(d)
    (d isa Exponential || d isa Gamma) && _is_erlang_shape(d) &&
        return _leaf_stage(d)
    return _moment_stage(d)
end

@doc raw"""
Lower a delay distribution to its compartment-stage structure.

An `Exponential(θ)` leaf gives one stage at rate ``1/\theta``; an `Erlang(k,
θ)` leaf (an integer-shape `Gamma`) gives `k` stages at rate ``1/\theta``.
Exact only for Exponential / Erlang leaves; any other family throws unless
`moment_match = true`, which lowers to the nearest Erlang chain by matching the
mean and squared coefficient of variation `c² = var / mean²` (`stages =
round(1 / c²)`, `rate = stages / mean`). An over-dispersed delay (`c² > 1`)
still throws — see [`lower`](@ref) for that case.

# Arguments

  - `d`: an Exp/Erlang delay leaf to lower.

# Keyword Arguments

  - `name`: the [`ChainStage`](@ref) name (default `:delay`).
  - `moment_match`: lower a non-Erlang leaf to the nearest Erlang chain
    instead of throwing (default `false`).

# Examples

```jldoctest
using LoweredDistributions, Distributions
using LoweredDistributions: compartment_stages

compartment_stages(Gamma(3.0, 1.5))

# output

1-element Vector{ChainStage{Float64}}:
 ChainStage(delay: 3 stages @ rate 0.6667)
```

# See also

  - [`ChainStage`](@ref): the per-stage record.
  - [`ErlangChain`](@ref): wraps the returned vector as an
    [`AbstractChainTrick`](@ref).
  - [`lower`](@ref): the adaptive fit that also covers `c² > 1`.
"""
function compartment_stages(
        d; name::Symbol = :delay, moment_match::Bool = false
    )
    _check_distribution_input(d, "compartment_stages")
    s = _stage(d, moment_match)
    return [ChainStage(name, s.rate, s.stages)]
end
