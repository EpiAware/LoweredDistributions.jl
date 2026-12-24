# A chain whose moves start new individuals, which run through it in turn.

@doc raw"""
    BranchingCTMC(chain, births, start)

A [`CTMC`](@ref) in which individuals start new ones.

An individual moves between the states of `chain`, whose generator is ``Q``.
While in state ``i`` it starts new individuals in state ``j`` at the mean rate ``B_{ij}`` of `births`.
The expected numbers ``u`` in the states follow

```math
\frac{du}{dt} = (Q + B)^\top u, \qquad u(0) = \text{start},
```

which [`ode_problem`](@ref) builds.
An absorbing state counts everyone who has reached it.

`lower` of a ComposedDistributions `branching` process gives one.

# Arguments

  - `chain`: the [`CTMC`](@ref) each individual moves through.
  - `births`: the matrix ``B``, with a row and a column for each state.
  - `start`: the expected number in each state at time zero.

# Examples

```jldoctest
using LoweredDistributions
using LoweredDistributions: BranchingCTMC, ctmc

chain = ctmc(:infectious => (:recovered => 0.25))
BranchingCTMC(chain, [0.5 0.0; 0.0 0.0], [1.0, 0.0])

# output

BranchingCTMC(2 states)
```

See also [`ode_problem`](@ref) and [`state_index`](@ref).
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

    function BranchingCTMC(
            chain::C, births::B, start::S
        ) where {
            C <: CTMC, B <: AbstractMatrix{<:Real},
            S <: AbstractVector{<:Real},
        }
        n = length(chain.states)
        size(births) == (n, n) && length(start) == n || throw(
            ArgumentError(
                "a chain of $n states needs a $(n)x$(n) matrix of births and " *
                    "a start of length $n; got $(size(births)) and " *
                    "$(length(start))"
            )
        )
        all(x -> primal(x) >= 0, births) && all(x -> primal(x) >= 0, start) ||
            throw(ArgumentError("births and start must be non-negative"))
        return new{C, B, S}(chain, births, start)
    end
end

function Base.show(io::IO, m::BranchingCTMC)
    print(io, "BranchingCTMC(", length(m.chain.states), " states)")
    return nothing
end

function Base.:(==)(a::BranchingCTMC, b::BranchingCTMC)
    return a.chain == b.chain && a.births == b.births && a.start == b.start
end

state_index(m::BranchingCTMC, s::Symbol) = state_index(m.chain, s)

# The expected numbers, and not the paths, are all a mean birth rate gives.
function _generator(m::BranchingCTMC)
    throw(
        ArgumentError(
            "a BranchingCTMC gives expected numbers only, so it has no " *
                "network or jump process; use `ode_problem`"
        )
    )
end
