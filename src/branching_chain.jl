# A chain in which individuals start new ones, which run through it in turn.

@doc raw"""
    BranchingCTMC(chain, births, start)

The lowering of a branching process: a [`CTMC`](@ref) in which individuals start new ones.

An individual moves between the states of `chain`, whose generator is ``Q``.
While in state ``i`` it starts new individuals in state ``j`` at the mean rate ``B_{ij}`` of `births`.
The expected numbers ``u`` in the states follow

```math
\frac{du}{dt} = (Q + B)^\top u, \qquad u(0) = \text{start}.
```

It is a type of its own because `u` does not sum to one, so nothing that reads a `CTMC` as probabilities can take it.

See also [`ode_problem`](@ref).
"""
struct BranchingCTMC{
        C <: CTMC, B <: AbstractMatrix{<:Real}, S <: AbstractVector{<:Real},
    } <: AbstractLowering
    "The chain each individual moves through."
    chain::C
    "The mean rate at which one in the row's state starts one in the column's."
    births::B
    "The expected number in each state at time zero."
    start::S
end

function Base.show(io::IO, m::BranchingCTMC)
    print(io, "BranchingCTMC(", length(m.chain.states), " states)")
    return nothing
end

state_index(m::BranchingCTMC, s::Symbol) = state_index(m.chain, s)

function _generator(m::BranchingCTMC)
    throw(
        ArgumentError(
            "a lowered branching process gives expected numbers only, so it " *
                "has no network or jump process; use `ode_problem`"
        )
    )
end
