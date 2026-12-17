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
There are no `mean` or `var` methods.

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
        all(x -> x >= 0, v) ||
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

function Base.show(io::IO, d::PiecewiseMatrixExponential)
    print(
        io, "PiecewiseMatrixExponential(", length(d.α), " stages, ",
        length(d.multipliers), " intervals)"
    )
    return nothing
end

# One interval of length `Δ` at multiplier `m`: the step's transition matrix
# `exp(m S Δ)` and the integral `∫_0^Δ exp(m S u) du v`, both read from one
# block-matrix exponential of `[m S  v; 0  0] Δ`.
function _piecewise_step(S, v, m, Δ)
    n = length(v)
    # Padded by constant selector products: `vcat` of a tracked matrix and a
    # plain one is ambiguous under ReverseDiff.
    J = Matrix{Float64}(I, n + 1, n)
    last_column = [i == n + 1 ? 1.0 : 0.0 for _ in 1:1, i in 1:(n + 1)]
    block = J * (Δ .* (m .* S)) * transpose(J) + (J * (Δ .* v)) * last_column
    E = _matrix_exp(block)
    return E[1:n, 1:n], E[1:n, n + 1]
end

# `α' P(τ)` and `∫_0^τ α' P(u) v du`, the two quantities every method reads.
function _piecewise_scan(α, S, v, breaks, multipliers, τ)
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

function Distributions.pdf(d::PiecewiseMatrixExponential, t::Real)
    t < 0 && return zero(float(t))
    a, _ = _piecewise_scan(d.α, d.S, d.v, d.breaks, d.multipliers, float(t))
    return sum(a .* d.v) / d.norm
end

function Distributions.logpdf(d::PiecewiseMatrixExponential, t::Real)
    t < 0 && return oftype(float(t), -Inf)
    return log(Distributions.pdf(d, t))
end

function Distributions.cdf(d::PiecewiseMatrixExponential, t::Real)
    t < 0 && return zero(float(t))
    _, accumulated = _piecewise_scan(
        d.α, d.S, d.v, d.breaks, d.multipliers, float(t)
    )
    return accumulated / d.norm
end

function Distributions.ccdf(d::PiecewiseMatrixExponential, t::Real)
    return one(float(t)) - Distributions.cdf(d, t)
end

# Invert the cdf by bisection, doubling the upper bracket until it holds `u`.
function Distributions.quantile(d::PiecewiseMatrixExponential, u::Real)
    0 <= u <= 1 || throw(DomainError(u, "the probability must be in [0, 1]"))
    u == 0 && return 0.0
    u == 1 && return Inf
    hi = max(isempty(d.breaks) ? 1.0 : float(last(d.breaks)), 1.0)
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

function Base.rand(rng::AbstractRNG, d::PiecewiseMatrixExponential)
    return Distributions.quantile(d, rand(rng))
end
