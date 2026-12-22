# A matrix-exponential law with a general exit vector.

@doc raw"""
    MatrixExponential(α, S, v)

The law with density proportional to `α' exp(S t) v` on `t ≥ 0`.

This is the generation time implied by a compartmental model with stages.
`S` is the sub-generator of the infected stages, `α` the initial distribution over them and `v` the per-stage infectiousness.
The density is normalised by `α' (-S)^-1 v`, the expected total infectiousness.

With a [`PiecewiseCTMC`](@ref) in place of `S`, the rates change with time and the law is `α' P(τ) v` for the product `P(τ)` of the interval transition matrices, with the same normalisation.

[`PhaseTypeDist`](@ref) is the case where `v` is the exit-rate vector `-S 1`.
A general `v` gives a law with the same evaluation but a different weighting of the stages.

The cdf is `α' expm1(S t) S^-1 v / (α' (-S)^-1 v)`.
Moments come from powers of `(-S)^-1`.
The moment generating function is `α' (-S - t I)^-1 v / (α' (-S)^-1 v)`, finite for `t` below the decay rate of the stages, and the characteristic function is the same with `-S - i t I`.
The Laplace transform `E[exp(-r T)]` is `mgf(d, -r)`.
`rand` inverts the cdf by bisection.

# Arguments

  - `α`: initial distribution over the stages; non-negative and summing to one.
  - `S`: sub-generator of the stages (see [`PhaseType`](@ref)).
  - `v`: per-stage infectiousness; non-negative with at least one positive entry reachable from `α`.

# Examples

```jldoctest
julia> using LoweredDistributions, Distributions

julia> d = MatrixExponential([1.0, 0.0], [-2.0 2.0; 0.0 -2.0], [0.0, 1.0]);

julia> mean(d) ≈ 1.0
true

julia> cdf(d, 0.0)
0.0

julia> mgf(d, 1.0) ≈ 4.0
true
```
"""
struct MatrixExponential{
        A <: AbstractVector{<:Real}, M <: AbstractMatrix{<:Real},
        V <: AbstractVector{<:Real}, T <: Real,
    } <: ContinuousUnivariateDistribution
    "Initial distribution over the stages."
    α::A
    "Sub-generator of the stages."
    S::M
    "Per-stage infectiousness."
    v::V
    "The normalising constant `α' (-S)^-1 v`."
    norm::T

    function MatrixExponential(
            α0::AbstractVector{<:Real}, S0::AbstractMatrix{<:Real},
            v0::AbstractVector{<:Real}
        )
        α, S, v = _dense(α0), _dense(S0), _dense(v0)
        k = length(α)
        size(S) == (k, k) || throw(
            ArgumentError("S must be $(k)x$(k) for $(k) stages; got $(size(S))")
        )
        length(v) == k || throw(
            ArgumentError("v must have length $(k); got $(length(v))")
        )
        isapprox(sum(α), 1; atol = 1.0e-8) ||
            throw(ArgumentError("α must sum to one; got sum = $(sum(α))"))
        all(x -> x >= -1.0e-9, α) ||
            throw(ArgumentError("α entries must be non-negative"))
        all(x -> x >= 0, v) ||
            throw(ArgumentError("v entries must be non-negative"))
        _validate_subgenerator(S)
        z = sum(α .* _solve(-S, v))
        z > 0 || throw(
            ArgumentError(
                "the expected total infectiousness α' (-S)^-1 v must be " *
                    "positive; got $z"
            )
        )
        return new{typeof(α), typeof(S), typeof(v), typeof(z)}(α, S, v, z)
    end
end

Base.minimum(::MatrixExponential) = 0.0
Base.maximum(::MatrixExponential) = Inf
Distributions.insupport(::MatrixExponential, x::Real) = x >= 0

function Base.show(io::IO, d::MatrixExponential)
    print(io, "MatrixExponential(", length(d.α), " stages)")
    return nothing
end

function Distributions.pdf(d::MatrixExponential, t::Real)
    t < 0 && return zero(float(t))
    return sum(d.α .* (matrix_exp(d.S .* t) * d.v)) / d.norm
end

function Distributions.logpdf(d::MatrixExponential, t::Real)
    t < 0 && return oftype(float(t), -Inf)
    E, logscale = matrix_exp_scaled(d.S .* t)
    dens = sum(d.α .* (E * d.v))
    return log(dens) + logscale - log(d.norm)
end

# `exp(S t) - I` is formed by `matrix_expm1`, which keeps the left tail
# accurate. `S^-1` commutes with `exp(S t)`, so it is applied to `v` first.
function Distributions.cdf(d::MatrixExponential, t::Real)
    t < 0 && return zero(float(t))
    return sum(d.α .* (matrix_expm1(d.S .* t) * _solve(d.S, d.v))) / d.norm
end

# The survival is `α' exp(S t) (-S)^-1 v / norm`, taken directly so the right
# tail does not round to zero.
function Distributions.ccdf(d::MatrixExponential, t::Real)
    return exp(Distributions.logccdf(d, t))
end
function Distributions.logccdf(d::MatrixExponential, t::Real)
    t < 0 && return zero(float(t))
    E, logscale = matrix_exp_scaled(d.S .* t)
    return log(sum(d.α .* (E * _solve(-d.S, d.v)))) + logscale - log(d.norm)
end

# `E[T^k] = k! α' (-S)^-(k+1) v / norm`.
function _me_moments(d::MatrixExponential)
    N = -d.S
    w1 = _solve(N, d.v)
    w2 = _solve(N, w1)
    m1 = sum(d.α .* w2) / d.norm
    m2 = 2 * sum(d.α .* _solve(N, w2)) / d.norm
    return m1, m2 - m1^2
end

Statistics.mean(d::MatrixExponential) = first(_me_moments(d))
Statistics.var(d::MatrixExponential) = last(_me_moments(d))

# Invert the cdf by bisection, doubling the upper bracket until it holds `u`.
function Distributions.quantile(d::MatrixExponential, u::Real)
    0 <= u <= 1 || throw(DomainError(u, "the probability must be in [0, 1]"))
    u == 0 && return 0.0
    u == 1 && return Inf
    hi = max(Statistics.mean(d), 1.0)
    while Distributions.cdf(d, hi) < u
        hi *= 2
    end
    lo = 0.0
    for _ in 1:100
        mid = (lo + hi) / 2
        Distributions.cdf(d, mid) < u ? (lo = mid) : (hi = mid)
        hi - lo <= 1.0e-12 * hi && break
    end
    return (lo + hi) / 2
end

function Base.rand(rng::AbstractRNG, d::MatrixExponential)
    return Distributions.quantile(d, rand(rng))
end

# `E[exp(t T)]`. It is finite for `t` below the decay rate `-λ`, where `λ` is
# the largest eigenvalue of `S`: `-S - t I` is then a nonsingular M-matrix,
# which is exactly when every pivot of its elimination is positive. The Laplace
# transform `E[exp(-r T)]` is `mgf(d, -r)`, defined for every `r ≥ 0`.
function Distributions.mgf(d::MatrixExponential, t::Real)
    x, finite = _solve_pivots(-d.S - t * I, d.v)
    finite || throw(
        DomainError(
            t, "the moment generating function diverges at t = $t; it needs " *
                "t below the decay rate of the stages"
        )
    )
    return sum(d.α .* x) / d.norm
end

# `E[exp(i t T)]`, defined for every real `t`.
function Distributions.cf(d::MatrixExponential, t::Real)
    return sum(d.α .* _solve(-d.S - (im * t) * I, d.v)) / d.norm
end
