module LoweredDistributionsCatalystExt

# Catalyst.jl bridge: the stages of a lowered delay as species and reactions.

import LoweredDistributions: linear_chain_reactions, reaction_system,
    next_generation_matrices
using LoweredDistributions: AbstractChainTrick, CTMC, PhaseType, PiecewiseCTMC,
    lower
using Catalyst: Catalyst, Reaction, ReactionSystem, @species, default_t

const _Stages = Union{AbstractChainTrick, CTMC}

function linear_chain_reactions(dist, args...; kwargs...)
    return linear_chain_reactions(lower(dist), args...; kwargs...)
end

function linear_chain_reactions(chain::_Stages, to; prefix::Symbol = :stage)
    pt = PhaseType(chain)
    stages = [_stage(prefix, j) for j in eachindex(pt.α)]
    return (species = stages, reactions = _stage_reactions(pt, stages, to))
end

function linear_chain_reactions(
        chain::_Stages, from, to; prefix::Symbol = :stage
    )
    pt = _single_start(PhaseType(chain))
    first_stage = findfirst(>(0), pt.α)
    stages = map(eachindex(pt.α)) do j
        j == first_stage ? from : _stage(prefix, j)
    end
    reactions = _stage_reactions(pt, stages, to)
    others = deleteat!(copy(stages), first_stage)
    return (species = [from; others], reactions = reactions)
end

function _stage(prefix::Symbol, j::Int)
    t = default_t()
    return only(@species $(Symbol(prefix, j))(t))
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
        m::PiecewiseCTMC, from, to; prefix::Symbol = :stage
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
        dist, from, to; prefix::Symbol = :stage, name::Symbol = :lowered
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
    substituted = Catalyst.Symbolics.substitute.(M, Ref(values))
    out = Catalyst.Symbolics.value.(substituted)
    unresolved = unique(string.(filter(x -> !(x isa Real), out)))
    isempty(unresolved) || throw(
        ArgumentError(
            "`values` must give a number for every parameter and every " *
                "species that is not infected; got $unresolved"
        )
    )
    return Float64.(out)
end

end
