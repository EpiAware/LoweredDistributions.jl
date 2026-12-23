module LoweredDistributionsCatalystExt

# Catalyst.jl bridge: the stages of a lowered delay as species and reactions.

import LoweredDistributions: linear_chain_reactions, reaction_system,
    next_generation_matrices
using LoweredDistributions: AbstractChainTrick, CTMC, PhaseType, PiecewiseCTMC,
    _transient_states, lower
using Catalyst: Catalyst, Reaction, ReactionSystem, @species, default_t

const _Stages = Union{AbstractChainTrick, CTMC}

function linear_chain_reactions(dist, args...; kwargs...)
    return linear_chain_reactions(lower(dist), args...; kwargs...)
end

function linear_chain_reactions(
        chain::_Stages, to; prefix::Union{Symbol, Nothing} = nothing
    )
    pt = PhaseType(chain)
    stages = map(_species, _stage_names(chain, pt, prefix))
    _check_new(stages, (to,))
    return (species = stages, reactions = _stage_reactions(pt, stages, to))
end

function linear_chain_reactions(
        chain::_Stages, from, to; prefix::Union{Symbol, Nothing} = nothing
    )
    law = PhaseType(chain)
    pt = _single_start(law)
    first_stage = findfirst(>(0), pt.α)
    # A chain rebuilt to start in one stage no longer has the stages it named.
    stages = map(_species, _stage_names(pt === law ? chain : pt, pt, prefix))
    others = deleteat!(copy(stages), first_stage)
    _check_new(others, (from, to))
    stages[first_stage] = from
    reactions = _stage_reactions(pt, stages, to)
    return (species = [from; others], reactions = reactions)
end

function _species(name::Symbol)
    t = default_t()
    return only(@species $name(t))
end
# A `CTMC` names its own stages; those of another chain are numbered.
_stage_names(chain, pt, ::Nothing) = _stage_names(chain, pt, :stage)
function _stage_names(chain, pt, prefix::Symbol)
    return [Symbol(prefix, j) for j in eachindex(pt.α)]
end
function _stage_names(chain::CTMC, pt, ::Nothing)
    return [Symbol(chain.states[j]) for j in _transient_states(chain)]
end
_stage_names(chain::CTMC, pt, prefix::Symbol) =
    _stage_names(pt, pt, prefix)

# Two stages with one name would be one species, and the delay would be wrong.
function _check_new(stages, given)
    for x in stages, g in given
        isequal(x, g) && throw(
            ArgumentError(
                "a stage of this delay has the name of the species $g; give " *
                    "`prefix` to number the stages instead"
            )
        )
    end
    return nothing
end

# The moves between stages, and out of each stage to `to`.
function _stage_reactions(pt::PhaseType, stages, to)
    S = pt.S
    reactions = Reaction[]
    for i in eachindex(stages)
        for j in eachindex(stages)
            i != j && S[i, j] > 0 &&
                push!(reactions, Reaction(S[i, j], [stages[i]], [stages[j]]))
        end
        out = -sum(S[i, :])
        out > 0 && push!(reactions, Reaction(out, [stages[i]], [to]))
    end
    return reactions
end

# The same law with every individual starting in one stage, so that stage can be
# the `from` species. A mixture of two exponentials becomes the faster stage,
# then the slower one with some probability.
function _single_start(pt::PhaseType)
    α, S = pt.α, pt.S
    count(>(0), α) == 1 && return pt
    if length(α) == 2 && iszero(S[1, 2]) && iszero(S[2, 1])
        fast, slow = S[1, 1] <= S[2, 2] ? (1, 2) : (2, 1)
        λ, μ = -S[fast, fast], -S[slow, slow]
        onward = α[slow] * (λ - μ)
        return PhaseType([one(λ), zero(λ)], [-λ onward; zero(λ) -μ])
    end
    throw(
        ArgumentError(
            "this delay starts in $(count(>(0), α)) of its stages, so `from` " *
                "cannot be the first one. Use " *
                "`linear_chain_reactions(delay, to)` for the stages alone, " *
                "and split arrivals between them with " *
                "`initial_distribution(delay)`"
        )
    )
end

# A piecewise hazard on an exponential base is one reaction whose rate is the
# base rate times the multiplier in force at `t`.
function linear_chain_reactions(
        m::PiecewiseCTMC, from, to; prefix::Union{Symbol, Nothing} = nothing
    )
    length(m.chain.states) == 2 || throw(
        ArgumentError(
            "only a piecewise hazard on one exponential stage has reactions; " *
                "this one has $(length(m.chain.states)) states"
        )
    )
    t = default_t()
    rate = m.chain.Q[1, 2]
    multiplier = m.multipliers[end]
    for k in reverse(eachindex(m.breaks))
        multiplier = ifelse(t < m.breaks[k], m.multipliers[k], multiplier)
    end
    reaction = Reaction(rate * multiplier, [from], [to])
    return (species = [from], reactions = [reaction])
end

function reaction_system(
        dist, from, to; prefix::Union{Symbol, Nothing} = nothing,
        name::Symbol = :lowered
    )
    built = linear_chain_reactions(dist, from, to; prefix)
    return ReactionSystem(built.reactions, default_t(); name)
end

# `F` is the Jacobian, at the disease-free state, of the flow that new-infection
# reactions put into the infected species, and `V = F - J` where `J` is the
# Jacobian of the whole flow, so `dx/dt = J x = (F - V) x`.
function next_generation_matrices(
        rs::ReactionSystem, infected::AbstractVector, values::AbstractDict
    )
    species = Catalyst.species(rs)
    rows = [_species_index(species, x) for x in infected]
    net = Catalyst.netstoichmat(rs)[rows, :]
    laws = Catalyst.oderatelaw.(Catalyst.reactions(rs))
    isnew = _new_infection.(Ref(rs), Ref(rows), 1:length(laws))
    flow = net * laws
    new_flow = max.(net, 0) * (isnew .* laws)
    zeroed = merge(Dict(x => 0.0 for x in infected), Dict(values))
    jacobian(f) = _evaluate(Catalyst.Symbolics.jacobian(f, infected), zeroed)
    F = jacobian(new_flow)
    return (F = F, V = F - jacobian(flow))
end

function _species_index(species, x)
    i = findfirst(isequal(x), species)
    i === nothing && throw(
        ArgumentError("the infected species $x is not a species of the network")
    )
    return i
end

# A reaction creates new infections when it consumes a species that is not
# infected and changes an infected species upwards.
function _new_infection(rs::ReactionSystem, rows, r::Int)
    consumed = Catalyst.substoichmat(rs)[:, r] .> 0
    consumed[rows] .= false
    return any(consumed) && any(Catalyst.netstoichmat(rs)[rows, r] .> 0)
end

function _evaluate(M, values)
    # `fold` works out a rate in time to a number once the time is in.
    substituted = Catalyst.Symbolics.substitute.(
        M, Ref(values); fold = Val(true)
    )
    out = Catalyst.Symbolics.value.(substituted)
    unresolved = unique(string.(filter(x -> !(x isa Real), out)))
    isempty(unresolved) || throw(
        ArgumentError(
            "`values` must give a number for every parameter, every species " *
                "that is not infected and, when a rate changes over time, " *
                "the time `t`; got $unresolved"
        )
    )
    return Float64.(out)
end

end
