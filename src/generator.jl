# The full generator of any lowering, absorbing states included, and its start
# distribution: what every backend reads.
function _generator(m::Union{CTMC, AbstractChainTrick})
    chain = _as_ctmc(m)
    return (Q = chain.Q, u0 = _start(chain))
end

# The start distribution over all the states: the first state unless given.
function _start(m::CTMC)
    m.init === nothing || return m.init
    return [
        i == 1 ? one(eltype(m.Q)) : zero(eltype(m.Q))
            for i in eachindex(m.states)
    ]
end

@doc raw"""
    subgenerator(m::AbstractLowering)

The generator of `m` restricted to its transient states.

For a [`PhaseType`](@ref), [`Coxian`](@ref) or [`ErlangChain`](@ref) this is the sub-generator `S`.
For a [`CTMC`](@ref) it is `Q` without the rows and columns of the absorbing states, in the order the states were given.
Its negative is the transition matrix of the infected compartments in a next-generation matrix.

# Examples

```jldoctest
julia> using LoweredDistributions, Distributions

julia> using LoweredDistributions: subgenerator

julia> subgenerator(lower(Gamma(2.0, 0.5)))
2×2 Matrix{Float64}:
 -2.0   2.0
  0.0  -2.0
```

See also [`initial_distribution`](@ref).
"""
subgenerator(m::AbstractChainTrick) = PhaseType(m).S

function subgenerator(m::CTMC)
    transient = _transient_states(m)
    return m.Q[transient, transient]
end

@doc raw"""
    initial_distribution(m::AbstractLowering)

The probability of starting in each transient state of `m`, in the order of [`subgenerator`](@ref).

For a [`CTMC`](@ref) with an initial distribution that puts mass on an absorbing state, the entries sum to less than one.

# Examples

```jldoctest
julia> using LoweredDistributions, Distributions

julia> using LoweredDistributions: initial_distribution

julia> initial_distribution(lower(Gamma(2.0, 0.5)))
2-element Vector{Float64}:
 1.0
 0.0
```
"""
initial_distribution(m::AbstractChainTrick) = PhaseType(m).α

initial_distribution(m::CTMC) = _start(m)[_transient_states(m)]

_transient_states(m::CTMC) = setdiff(eachindex(m.states), _absorbing_states(m))

# The Kolmogorov forward equation `du/dt = Q' u`, with `Q'` as the parameter.
_kolmogorov!(du, u, Qt, t) = mul!(du, Qt, u)
