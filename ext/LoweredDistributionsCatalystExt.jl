module LoweredDistributionsCatalystExt

# Catalyst.jl bridge: the stages of a lowered delay as species and reactions.

import LoweredDistributions: linear_chain_reactions, reaction_system,
    next_generation_matrices
using LoweredDistributions: CTMC, PhaseType, PiecewiseCTMC, _Stages, _moves,
    _single_start, _transient_states, linear_chain_rates, lower
using Catalyst: Catalyst, Reaction, ReactionSystem, @parameters, @species,
    default_t

function linear_chain_reactions(dist, args...; kwargs...)
    return linear_chain_reactions(lower(dist), args...; kwargs...)
end

function linear_chain_reactions(
        chain::_Stages, to; prefix::Union{Symbol, Nothing} = nothing
    )
    pt = PhaseType(chain)
    names = _names(prefix, Symbol(:to_, Catalyst.getname(to)))
    stages = map(_species, _stage_names(chain, pt, names, prefix))
    _check_new(stages, (to,))
    return _network(pt, stages, to, names.rate)
end

function linear_chain_reactions(
        chain::_Stages, from, to; prefix::Union{Symbol, Nothing} = nothing
    )
    law = PhaseType(chain)
    pt = _single_start(law)
    first_stage = findfirst(>(0), pt.α)
    # A chain rebuilt to start in one stage no longer has the stages it named.
    names = _names(prefix, _between(from, to))
    named = pt === law ? chain : pt
    stages = map(_species, _stage_names(named, pt, names, prefix))
    others = deleteat!(copy(stages), first_stage)
    _check_new(others, (from, to))
    stages[first_stage] = from
    built = _network(pt, stages, to, names.rate)
    return merge(built, (; species = [from; others]))
end

function _species(name::Symbol)
    t = default_t()
    return only(@species $name(t))
end
# What the names of the stages and rates start with. Without a prefix they hold
# the species that the delay joins, so that two delays in a network stay apart.
_names(prefix::Symbol, ends) = (; stage = prefix, rate = Symbol(prefix, :_rate))
function _names(::Nothing, ends::Symbol)
    return (; stage = Symbol(ends, :_stage), rate = Symbol(ends, :_rate))
end
_between(from, to) = Symbol(Catalyst.getname(from), :_to_, Catalyst.getname(to))
# A `CTMC` names its own stages; those of another chain are numbered.
function _stage_names(chain, pt, names, prefix)
    return [Symbol(names.stage, j) for j in eachindex(pt.α)]
end
function _stage_names(chain::CTMC, pt, names, ::Nothing)
    return [Symbol(chain.states[j]) for j in _transient_states(chain)]
end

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

# The moves between stages, and out of each stage to `to`, each at a rate that
# is a parameter of the network.
function _network(pt::PhaseType, stages, to, name)
    ends = [stages; to]
    moves = _moves(pt)
    rates = [
        _parameter(Symbol(name, n), rate) for (n, (_, _, rate)) in
            enumerate(moves)
    ]
    reactions = map(moves, rates) do (i, j, _), rate
        return Reaction(rate, [ends[i]], [ends[j]])
    end
    return (; species = stages, reactions, rates)
end

_parameter(name::Symbol, value) = only(@parameters $name = value)

# A piecewise hazard on an exponential base is one reaction whose rate is the
# base rate times the multiplier in force at `t`. All of them are parameters.
function linear_chain_reactions(
        m::PiecewiseCTMC, from, to; prefix::Union{Symbol, Nothing} = nothing
    )
    values = linear_chain_rates(m, from, to)
    base = prefix === nothing ? _between(from, to) : prefix
    rate = _parameter(Symbol(base, :_rate1), first(values))
    multipliers = [
        _parameter(Symbol(base, :_multiplier, k), value)
            for (k, value) in enumerate(values[2:end])
    ]
    t = default_t()
    multiplier = multipliers[end]
    for k in reverse(eachindex(m.breaks))
        multiplier = ifelse(t < m.breaks[k], multipliers[k], multiplier)
    end
    reaction = Reaction(rate * multiplier, [from], [to])
    return (
        species = [from], reactions = [reaction], rates = [rate; multipliers],
    )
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
    zeroed = merge(
        Dict{Any, Any}(Catalyst.ModelingToolkitBase.initial_conditions(rs)),
        Dict(x => 0.0 for x in infected), Dict(values)
    )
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
