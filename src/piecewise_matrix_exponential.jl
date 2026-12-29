# The matrix-exponential law of a piecewise chain.

@doc raw"""
    MatrixExponential(α, chain::PiecewiseCTMC, v)

The law with density proportional to `α' P(τ) v` on `τ ≥ 0`, where `P(τ)` is the transition matrix of the transient states of the [`PiecewiseCTMC`](@ref) `chain` over `[0, τ]`.

It is [`MatrixExponential`](@ref) for a chain whose rate multiplier changes with time, and this is the method of `MatrixExponential` that takes a chain.
The type it returns, `PiecewiseMatrixExponential`, is `public` and not exported.
On the interval `[breaks[k - 1], breaks[k])` the sub-generator is `multipliers[k] * S`, and `P(τ)` is the product of the matrix exponentials of the intervals `[0, τ]` crosses.
The density is normalised by `Z = ∫ α' P(τ) v dτ`, which is finite when the last multiplier is positive.
With equal multipliers `c` it is `MatrixExponential(α, c * S, v)`.

The time `τ` is measured from the start of the chain.
A chain that starts later in calendar time is the same chain with its breaks moved earlier by the start time.

The cdf is a sum over the intervals of `α' P(b) ∫ exp(m S u) du v`, and each integral comes with the step's transition matrix from one block-matrix exponential.
Every derivative rule is therefore the one of the matrix exponential, and the solve for `Z` is [`MatrixExponential`](@ref)'s elimination.
`rand` inverts the cdf by bisection.
The mean and variance come from the first two moments, each a sum over the intervals of `∫ (b + u)^k α' exp(m S u) v du` with the last interval in closed form.

# Arguments

  - `α`: initial distribution over the transient states; non-negative and summing to one.
  - `chain`: the [`PiecewiseCTMC`](@ref); its base chain's transient block is the sub-generator.
  - `v`: per-state weight; non-negative with at least one positive entry reachable from `α`.

# Examples

```jldoctest
julia> using LoweredDistributions, Distributions

julia> using LoweredDistributions: ctmc

julia> pw = PiecewiseCTMC(ctmc(:a => (:b => 2.0), :b => (:done => 2.0)), [1.0], [1.0, 1.0]);

julia> d = MatrixExponential([1.0, 0.0], pw, [0.0, 1.0]);

julia> cdf(d, 1.0) ≈ cdf(Gamma(2.0, 0.5), 1.0)
true
```

See also [`MatrixExponential`](@ref).
"""
struct PiecewiseMatrixExponential{
        A <: AbstractVector{<:Real}, M <: AbstractMatrix{<:Real},
        V <: AbstractVector{<:Real}, B <: AbstractVector{<:Real},
        C <: AbstractVector{<:Real}, T <: Real,
    } <: ContinuousUnivariateDistribution
    "Initial distribution over the transient states."
    α::A
    "Sub-generator of the transient states at multiplier one."
    S::M
    "Per-state weight."
    v::V
    "Strictly increasing, positive break times."
    breaks::B
    "The multiplier on each interval, one more than the breaks."
    multipliers::C
    "The normalising constant `∫ α' P(τ) v dτ`."
    norm::T

    function PiecewiseMatrixExponential(
            α0::AbstractVector{<:Real}, chain::PiecewiseCTMC,
            v0::AbstractVector{<:Real}
        )
        α, v = _dense(α0), _dense(v0)
        S = _dense(subgenerator(chain.chain))
        multipliers = _dense(chain.multipliers)
        k = length(α)
        size(S, 1) == k || throw(
            ArgumentError(
                "α must have one entry per transient state ($(size(S, 1))); " *
                    "got $k"
            )
        )
        length(v) == k || throw(
            ArgumentError("v must have length $(k); got $(length(v))")
        )
        isapprox(sum(α), 1; atol = 1.0e-8) ||
            throw(ArgumentError("α must sum to one; got sum = $(sum(α))"))
        all(x -> x >= -1.0e-9, α) ||
            throw(ArgumentError("α entries must be non-negative"))
        all(x -> primal(x) >= 0, v) ||
            throw(ArgumentError("v entries must be non-negative"))
        last(multipliers) > 0 || throw(
            ArgumentError(
                "the last multiplier must be positive for the law to " *
                    "normalise; got $(last(multipliers))"
            )
        )
        z = _piecewise_total(α, S, v, chain.breaks, multipliers)
        z > 0 || throw(
            ArgumentError(
                "the expected total weight α' P(τ) v integrated over τ must " *
                    "be positive; got $z"
            )
        )
        return new{
            typeof(α), typeof(S), typeof(v), typeof(chain.breaks),
            typeof(multipliers), typeof(z),
        }(α, S, v, chain.breaks, multipliers, z)
    end
end

function MatrixExponential(
        α::AbstractVector{<:Real}, chain::PiecewiseCTMC,
        v::AbstractVector{<:Real}
    )
    return PiecewiseMatrixExponential(α, chain, v)
end

Base.minimum(::PiecewiseMatrixExponential) = 0.0
Base.maximum(::PiecewiseMatrixExponential) = Inf
function Distributions.insupport(::PiecewiseMatrixExponential, x::Real)
    return x >= 0
end

function Distributions.namedparams(d::PiecewiseMatrixExponential)
    return (; d.α, d.S, d.v, d.breaks, d.multipliers)
end
function Distributions.partype(d::PiecewiseMatrixExponential)
    return promote_type(map(eltype, Distributions.params(d))...)
end

# The constructor takes a chain rather than these parameters.
function EpiAwareADTools.map_params(
        g::G, d::PiecewiseMatrixExponential
    ) where {G}
    chain = _as_ctmc(PhaseType(map(g, d.α), map(g, d.S)))
    steps = PiecewiseCTMC(chain, map(g, d.breaks), map(g, d.multipliers))
    return MatrixExponential(map(g, d.α), steps, map(g, d.v))
end

function Base.show(io::IO, d::PiecewiseMatrixExponential)
    print(
        io, "PiecewiseMatrixExponential(", length(d.α), " stages, ",
        length(d.multipliers), " intervals)"
    )
    return nothing
end

# `exp([m S  v 0 0; 0 0 1 0; 0 0 0 1; 0 0 0 0] Δ)` for `extra` columns beyond
# `S`. Its first block column after `S` is `∫_0^Δ exp(m S u) du v`, and each
# further one adds a power of `(Δ - u)` to the integrand. Padded by constant
# selector products: `vcat` of a tracked matrix and a plain one is ambiguous
# under ReverseDiff.
function _piecewise_exp(S, v, m, Δ, extra::Int)
    n = length(v)
    J = Matrix{Float64}(I, n + extra, n)
    first_column = [i == n + 1 ? 1.0 : 0.0 for _ in 1:1, i in 1:(n + extra)]
    chain = [
        i > n && j == i + 1 ? 1.0 : 0.0 for i in 1:(n + extra),
            j in 1:(n + extra)
    ]
    return matrix_exp(
        J * _together(m .* S, Δ) * transpose(J) +
            (J * (Δ .* v)) * first_column +
            Δ .* chain
    )
end

# One interval of length `Δ` at multiplier `m`: the step's transition matrix
# `exp(m S Δ)` and the integral `∫_0^Δ exp(m S u) du v`.
function _piecewise_step(S, v, m, Δ)
    n = length(v)
    E = _piecewise_exp(S, v, m, Δ, 1)
    return E[1:n, 1:n], E[1:n, n + 1]
end

# `α' P(τ)` and `∫_0^τ α' P(u) v du`, for the cdf and the normaliser.
function _piecewise_scan(α, S, v, breaks, multipliers, τ)
    isnan(τ) && throw(DomainError(τ, "the time must be a number"))
    a = α
    accumulated = zero(eltype(α))
    lower = zero(τ)
    for k in eachindex(multipliers)
        upper = k <= length(breaks) ? min(breaks[k], τ) : τ
        if upper > lower
            P, integral = _piecewise_step(S, v, multipliers[k], upper - lower)
            accumulated += sum(a .* integral)
            a = transpose(P) * a
            lower = upper
        end
        lower >= τ && break
    end
    return a, accumulated
end

# The normaliser: the finite intervals by the same scan, then the last
# interval's tail `α' P(b) (-m S)^-1 v` in closed form.
function _piecewise_total(α, S, v, breaks, multipliers)
    τ = isempty(breaks) ? zero(float(eltype(multipliers))) : last(breaks)
    a, accumulated = _piecewise_scan(α, S, v, breaks, multipliers, τ)
    tail = sum(a .* _solve(-S, v)) / last(multipliers)
    return accumulated + tail
end

# `α' P(τ)` without its scale, and the log of that scale, so that a late time
# does not underflow.
function _piecewise_start(α, S, breaks, multipliers, τ)
    isnan(τ) && throw(DomainError(τ, "the time must be a number"))
    a = α
    logscale = zero(eltype(S)) * zero(eltype(multipliers)) * zero(τ)
    lower = zero(τ)
    for k in eachindex(multipliers)
        upper = k <= length(breaks) ? min(breaks[k], τ) : τ
        if upper > lower
            Δ = multipliers[k] * (upper - lower)
            E, scale = matrix_exp_scaled(_together(S, Δ))
            a = transpose(E) * a
            logscale += scale
            lower = upper
        end
        lower >= τ && break
    end
    return a, logscale
end

# The density, the chance of having happened and the chance of still waiting,
# each before it is divided by the normaliser. The interval that holds `τ` is
# found inside, so that it is found again on each replay of a compiled tape.
function _piecewise_density(α, S, v, breaks, multipliers, τ)
    a, logscale = _piecewise_start(α, S, breaks, multipliers, τ)
    return exp(logscale) * sum(a .* v)
end
function _piecewise_logdensity(α, S, v, breaks, multipliers, τ)
    a, logscale = _piecewise_start(α, S, breaks, multipliers, τ)
    return log(sum(a .* v)) + logscale
end
_piecewise_happened(args...) = last(_piecewise_scan(args...))
function _piecewise_waiting(α, S, v, breaks, multipliers, τ)
    a, logscale = _piecewise_start(α, S, breaks, multipliers, τ)
    return exp(logscale) * _piecewise_left(a, S, v, breaks, multipliers, τ)
end
function _piecewise_logwaiting(α, S, v, breaks, multipliers, τ)
    a, logscale = _piecewise_start(α, S, breaks, multipliers, τ)
    return log(_piecewise_left(a, S, v, breaks, multipliers, τ)) + logscale
end

# The integral of the density from `τ` on, for the stages `a` at `τ`: what is
# left of the interval holding `τ`, the later finite intervals, then the last
# interval's tail.
function _piecewise_left(a, S, v, breaks::AbstractVector, multipliers, τ)
    left = zero(eltype(a)) * zero(eltype(v))
    # Enzyme cannot follow how `isless`, the default, compares two floats.
    first_later = searchsortedlast(breaks, τ; lt = <) + 1
    for j in first_later:length(breaks)
        width = j == first_later ? breaks[j] - τ : breaks[j] - breaks[j - 1]
        P, integral = _piecewise_step(S, v, multipliers[j], width)
        left += sum(a .* integral)
        a = transpose(P) * a
    end
    return left + sum(a .* _solve(-S, v)) / last(multipliers)
end

# Only a tracked time or break can move `τ` to another interval.
function _at_time(f::F, d::PiecewiseMatrixExponential, t::Real) where {F}
    T = promote_type(eltype(d.breaks), typeof(t))
    return _chosen_again(
        T, f, d.α, d.S, d.v, d.breaks, d.multipliers, float(t)
    )
end

function Distributions.pdf(d::PiecewiseMatrixExponential, t::Real)
    (t < 0 || t == Inf) && return zero(float(t))
    return _at_time(_piecewise_density, d, t) / d.norm
end

function Distributions.logpdf(d::PiecewiseMatrixExponential, t::Real)
    (t < 0 || t == Inf) && return oftype(float(t), -Inf)
    return _at_time(_piecewise_logdensity, d, t) - log(d.norm)
end

function Distributions.cdf(d::PiecewiseMatrixExponential, t::Real)
    t < 0 && return zero(float(t))
    t == Inf && return one(float(t))
    return _at_time(_piecewise_happened, d, t) / d.norm
end

function Distributions.ccdf(d::PiecewiseMatrixExponential, t::Real)
    t < 0 && return one(float(t))
    t == Inf && return zero(float(t))
    return _at_time(_piecewise_waiting, d, t) / d.norm
end

function Distributions.logccdf(d::PiecewiseMatrixExponential, t::Real)
    t < 0 && return zero(float(t))
    t == Inf && return oftype(float(t), -Inf)
    return _at_time(_piecewise_logwaiting, d, t) - log(d.norm)
end

function Distributions.quantile(d::PiecewiseMatrixExponential, u::Real)
    return _bisect_quantile(d, u, isempty(d.breaks) ? 1.0 : last(d.breaks))
end

function Base.rand(rng::AbstractRNG, d::PiecewiseMatrixExponential)
    return Distributions.quantile(d, rand(rng))
end

# The moments `E[T]` and `E[T^2]`. On interval `k` starting at `b`, time is
# `b + u`, so the integrals of `u^p exp(m S u) v` are needed for `p = 0, 1, 2`.
# One block-matrix exponential gives `I0 = ∫ exp(m S u) v du`,
# `D1 = ∫ (Δ - u) exp(m S u) v du` and `D2 = ∫ (Δ - u)^2 / 2 exp(m S u) v du`,
# from which `I1 = Δ I0 - D1` and `I2 = 2 D2 + Δ^2 I0 - 2 Δ D1`. The last
# interval is `∫_0^∞ u^p exp(m S u) du = p! (-m S)^-(p + 1)`.
function _piecewise_moments(d::PiecewiseMatrixExponential)
    n = length(d.v)
    T = promote_type(
        eltype(d.α), eltype(d.S), eltype(d.v), eltype(d.multipliers),
        eltype(d.breaks)
    )
    a = d.α
    lower = zero(eltype(d.breaks))
    m1 = zero(T)
    m2 = zero(T)
    for k in eachindex(d.breaks)
        Δ = d.breaks[k] - lower
        E = _piecewise_exp(d.S, d.v, d.multipliers[k], Δ, 3)
        I0, D1, D2 = E[1:n, n + 1], E[1:n, n + 2], E[1:n, n + 3]
        I1 = Δ .* I0 - D1
        I2 = 2 .* D2 + Δ^2 .* I0 - (2 * Δ) .* D1
        m1 += lower * sum(a .* I0) + sum(a .* I1)
        m2 += lower^2 * sum(a .* I0) + 2 * lower * sum(a .* I1) +
            sum(a .* I2)
        a = transpose(E[1:n, 1:n]) * a
        lower = d.breaks[k]
    end
    c = last(d.multipliers)
    w1 = _solve(-d.S, d.v)
    w2 = _solve(-d.S, w1)
    w3 = _solve(-d.S, w2)
    m1 += lower * sum(a .* w1) / c + sum(a .* w2) / c^2
    m2 += lower^2 * sum(a .* w1) / c + 2 * lower * sum(a .* w2) / c^2 +
        2 * sum(a .* w3) / c^3
    return m1 / d.norm, m2 / d.norm
end

Statistics.mean(d::PiecewiseMatrixExponential) = first(_piecewise_moments(d))

function Statistics.var(d::PiecewiseMatrixExponential)
    m1, m2 = _piecewise_moments(d)
    return m2 - m1^2
end
