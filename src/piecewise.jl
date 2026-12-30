# A chain whose rates are scaled by a multiplier that is constant on each of an
# ordered set of intervals.

@doc raw"""
    PiecewiseCTMC(chain, breaks, multipliers)

A [`CTMC`](@ref) whose generator is scaled by a multiplier that is constant on each interval.

On the interval `[breaks[k - 1], breaks[k])` the generator is `multipliers[k] * Q`, with `breaks[0] = 0` and the last interval running to infinity.
This is a proportional hazard on an exponential base: the states and the topology are fixed and only the speed changes, so it is index-inhomogeneous and does not collapse to one sub-generator.

A phase-type base is not supported.
Scaling its sub-generator by a multiplier changes the time scale, which is not a proportional hazard.

The transition probability over `[0, t]` is the product of the matrix exponentials of the intervals it crosses.

# Arguments

  - `chain`: the base [`CTMC`](@ref), at multiplier one.
  - `breaks`: strictly increasing, positive break times.
  - `multipliers`: one more entry than `breaks`, each non-negative. A zero multiplier freezes the chain on that interval.

# Examples

```jldoctest
julia> using LoweredDistributions

julia> using LoweredDistributions: ctmc, absorption_probability

julia> m = PiecewiseCTMC(ctmc(:on => (:done => 1.0)), [1.0], [1.0, 2.0]);

julia> p = absorption_probability(m, :done, 1.0);

julia> p ≈ 1 - exp(-1.0)
true
```

See also [`transition_probability`](@ref) and [`absorption_probability`](@ref).
"""
struct PiecewiseCTMC{
        C <: CTMC, B <: AbstractVector{<:Real}, M <: AbstractVector{<:Real},
    } <: AbstractLowering
    "The base chain, at multiplier one."
    chain::C
    "Strictly increasing, positive break times."
    breaks::B
    "The multiplier on each interval, one more than the breaks."
    multipliers::M

    function PiecewiseCTMC(
            chain::C, breaks::B, multipliers::M
        ) where {
            C <: CTMC, B <: AbstractVector{<:Real}, M <: AbstractVector{<:Real},
        }
        length(multipliers) == length(breaks) + 1 || throw(
            ArgumentError(
                "a piecewise chain needs one more multiplier than breaks; " *
                    "got " *
                    "$(length(breaks)) breaks and $(length(multipliers)) " *
                    "multipliers"
            )
        )
        all(>(0), breaks) && issorted(breaks; lt = <=) || throw(
            ArgumentError(
                "the breaks must be positive and strictly increasing; " *
                    "got $breaks"
            )
        )
        all(m -> primal(m) >= 0, multipliers) || throw(
            ArgumentError(
                "the multipliers must be non-negative; got $multipliers"
            )
        )
        return new{C, B, M}(chain, breaks, multipliers)
    end
end

function Base.show(io::IO, m::PiecewiseCTMC)
    print(
        io, "PiecewiseCTMC(", length(m.chain.states), " states, ",
        length(m.multipliers), " intervals)"
    )
    return nothing
end

function Base.:(==)(a::PiecewiseCTMC, b::PiecewiseCTMC)
    return a.chain == b.chain && a.breaks == b.breaks &&
        a.multipliers == b.multipliers
end

# The transition probabilities over `[0, t]`: the product of the matrix
# exponential of each interval the horizon crosses, in order.
function transition_probability(m::PiecewiseCTMC, t::Real)
    t >= 0 || throw(ArgumentError("the time gap must be non-negative; got $t"))
    n = length(m.chain.states)
    T = promote_type(
        eltype(m.chain.Q), eltype(m.multipliers), eltype(m.breaks),
        typeof(float(t))
    )
    P = T[i == j ? one(T) : zero(T) for i in 1:n, j in 1:n]
    lower = zero(T)
    for k in eachindex(m.multipliers)
        upper = k <= length(m.breaks) ? min(T(m.breaks[k]), T(t)) : T(t)
        if upper > lower
            step = m.multipliers[k] * (upper - lower)
            P = P * matrix_exp(_together(m.chain.Q, step))
            lower = upper
        end
        lower >= t && break
    end
    return P
end

function absorption_probability(
        m::PiecewiseCTMC, outcome::Symbol, t::Real;
        from::Union{Nothing, Symbol} = nothing,
    )
    j = _checked_outcome(m.chain, outcome)
    return _weighted_start(m.chain, from, transition_probability(m, t)[:, j])
end

# The Kolmogorov forward equation of a piecewise chain, `du/dt = c Q' u`,
# with the transposed generator and the multipliers flattened into one
# parameter vector `[vec(Q'); multipliers]` so a differentiated rate or
# multiplier is an ordinary array entry. The multiplier in force is held in
# `segment`, which a callback sets as the solver reaches each break: a
# right-hand side that looked the segment up from `t` would put a break inside
# a step and cost a first-order error. A break belongs to the interval it
# starts, as in the hazard modification.
struct _PiecewiseKolmogorov{B <: AbstractVector{<:Real}}
    n::Int
    breaks::B
    segment::Base.RefValue{Int}
end

function (f::_PiecewiseKolmogorov)(du, u, p, t)
    n = f.n
    c = p[n * n + f.segment[]]
    mul!(du, reshape(view(p, 1:(n * n)), n, n), u)
    du .*= c
    return nothing
end

# The flattened parameters `ode_problem` hands the solver.
function _piecewise_parameters(m::PiecewiseCTMC)
    return vcat(vec(permutedims(m.chain.Q)), m.multipliers)
end

# A time-varying generator has no single `Q`, so the backends that read one
# refuse instead of lowering the base chain.
function _generator(m::PiecewiseCTMC)
    throw(
        ArgumentError(
            "a PiecewiseCTMC has a time-varying generator; this backend " *
                "reads " *
                "a single generator and does not support it. Use " *
                "`transition_probability(m, t)` or " *
                "`absorption_probability(m, outcome, t)`."
        )
    )
end

# Thinning adds a `:noevent` state that nothing leaves, so it acts on the base
# chain and the multipliers are unchanged.
_as_ctmc(m::PiecewiseCTMC) = m
function _thinned(m::PiecewiseCTMC, p::Real)
    return PiecewiseCTMC(_thinned(m.chain, p), m.breaks, m.multipliers)
end

# The transient block and the start distribution are those of the base chain;
# the multipliers scale the generator in time and do not change either.
subgenerator(m::PiecewiseCTMC) = subgenerator(m.chain)
initial_distribution(m::PiecewiseCTMC) = initial_distribution(m.chain)

function parameters(m::PiecewiseCTMC)
    return (; rates = parameters(m.chain).rates, multipliers = m.multipliers)
end

function with_parameters(m::PiecewiseCTMC, nt::NamedTuple)
    chain = _unflatten(m.chain, nt.rates)
    return PiecewiseCTMC(chain, m.breaks, nt.multipliers)
end

_flat(m::PiecewiseCTMC) = vcat(_flat(m.chain), m.multipliers)

function _unflatten(m::PiecewiseCTMC, x::AbstractVector)
    r = length(_flat(m.chain))
    length(x) == r + length(m.multipliers) || throw(
        ArgumentError(
            "a piecewise chain with $r rate(s) and $(length(m.multipliers)) " *
                "multiplier(s) needs $(r + length(m.multipliers)) entries; " *
                "got $(length(x))"
        )
    )
    chain = _unflatten(m.chain, x[1:r])
    return PiecewiseCTMC(chain, m.breaks, x[(r + 1):end])
end
