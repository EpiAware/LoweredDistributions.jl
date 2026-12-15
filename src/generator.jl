# Internal: the full state-space generator (states x states, absorption
# included) and a default initial condition for any AbstractLowering. This is
# the shared numeric core `ode_problem` (in the SciMLBase extension) builds
# on; kept dependency-free (no SciMLBase import) so it works without that
# extension loaded, and so the extension itself stays a thin ODEProblem
# wrapper rather than duplicating this dispatch.
#
# A CTMC's own Q already spans every state (absorbing states included). An
# AbstractChainTrick's canonical PhaseType(α, S) only covers the TRANSIENT
# phases (S is a sub-generator, rows summing to <= 0); appending one more
# state for "absorbed", with each phase's shortfall exit rate as its entry,
# turns S into a full generator over `k + 1` states — the same shape a CTMC
# already has. That is what lets `ode_problem` treat every AbstractLowering
# uniformly.

function _generator(m::CTMC)
    T = eltype(m.Q)
    u0 = m.init === nothing ? _onehot(T, length(m.states), 1) : T.(m.init)
    return (Q = m.Q, u0 = u0)
end

function _generator(m::AbstractChainTrick)
    pt = PhaseType(m)
    k = length(pt.α)
    T = promote_type(eltype(pt.α), eltype(pt.S))
    Q = zeros(T, k + 1, k + 1)
    Q[1:k, 1:k] .= pt.S
    for i in 1:k
        Q[i, k + 1] = -sum(@view pt.S[i, :])
    end
    u0 = vcat(pt.α, zero(T))
    return (Q = Q, u0 = u0)
end

function _onehot(::Type{T}, n::Int, i::Int) where {T}
    return [j == i ? one(T) : zero(T) for j in 1:n]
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

initial_distribution(m::CTMC) = _generator(m).u0[_transient_states(m)]

_transient_states(m::CTMC) = setdiff(eachindex(m.states), _absorbing_states(m))

# The Kolmogorov forward equation `du/dt = Q' u`, with `Q'` as the parameter.
_kolmogorov!(du, u, Qt, t) = mul!(du, Qt, u)
