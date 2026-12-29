module LoweredDistributionsCatalystExt

# Catalyst.jl bridge: the stages of a lowered delay as species and reactions.

import LoweredDistributions: expand_delays, linear_chain_reactions,
    next_generation_matrices, reaction_system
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

# --- Delays written on the reactions of a network ----------------------------

# One delay that people in a species wait for: the moves between its stages and
# out of them, with rates that are parameters, and the reactions that happen at
# its end, each with the share of people it takes.
struct _Clock
    n::Int
    inside::Vector{Tuple{Int, Int, Any}}
    exits::Vector{Tuple{Int, Any}}
    ends::Vector{Tuple{Reaction, Any}}
end

# A species that delays leave. With several of them the first to end decides, so
# a stage holds one stage of each.
struct _Waiting
    species::Any
    stages::Vector{Any}
    clocks::Vector{_Clock}
end

function expand_delays(rs::ReactionSystem; name::Symbol = nameof(rs))
    reactions = Catalyst.reactions(rs)
    delayed = filter(_has_delay, reactions)
    isempty(delayed) && return rs
    _check_only_reactions(rs)
    foreach(_check_delayed, delayed)
    known = Dict{Symbol, Any}()
    waiting = map(unique(only(r.substrates) for r in delayed)) do x
        mine = filter(r -> isequal(only(r.substrates), x), delayed)
        return _waiting(x, mine, known)
    end
    totals = Dict{Any, Any}(w.species => sum(w.stages) for w in waiting)
    out = Reaction[]
    for r in reactions
        _has_delay(r) || _add!(out, r, _total(r.rate, totals), waiting)
    end
    foreach(w -> _add_waiting!(out, w, waiting), waiting)
    return _rebuild(rs, out, waiting, totals, name)
end

_has_delay(r) = Catalyst.hasmetadata(r, :delay)
_label(r, key, default = nothing) =
    Catalyst.hasmetadata(r, key) ? Catalyst.getmetadata(r, key) : default
_total(x, totals) = Catalyst.Symbolics.substitute(x, totals)

function _check_only_reactions(rs)
    MT = Catalyst.ModelingToolkitBase
    parts = (
        "sub-networks" => Catalyst.get_systems(rs),
        "equations" => filter(e -> !(e isa Reaction), Catalyst.equations(rs)),
        "events" => [MT.continuous_events(rs); MT.discrete_events(rs)],
        "jumps" => MT.jumps(rs), "noise terms" => MT.brownians(rs),
        "spatial variables" => Catalyst.get_sivs(rs),
    )
    for (what, found) in parts
        isempty(found) || throw(
            ArgumentError(
                "a network with delays can only have reactions, and this one " *
                    "has $what"
            )
        )
    end
    return nothing
end

function _check_delayed(r)
    one_person = length(r.substrates) == 1 && isequal(only(r.substoich), 1)
    one_person || throw(
        ArgumentError(
            "a delay is the time one individual spends in one species, so " *
                "`$r` needs one species on the left"
        )
    )
    _is_waits(r.rate) || throw(
        ArgumentError(
            "the delay sets the rate of `$r`; write `waits` as its rate"
        )
    )
    return nothing
end
_is_waits(rate) = Catalyst.Symbolics.issym(Catalyst.Symbolics.unwrap(rate)) &&
    Catalyst.getname(rate) === :waits

# The delays that leave species `x`. Reactions with a `share` are the ends of
# one delay, and each of the others has a delay of its own.
function _waiting(x, reactions, known)
    shared = filter(r -> _label(r, :share) !== nothing, reactions)
    alone = filter(r -> _label(r, :share) === nothing, reactions)
    clocks = _Clock[]
    isempty(shared) || push!(clocks, _split(x, shared, known))
    for r in alone
        push!(clocks, _clock(x, [(r, 1)], _delay_name(x, r), known))
    end
    n = prod(c -> c.n, clocks)
    base = Catalyst.getname(x)
    return _Waiting(x, [_species(Symbol(base, :_, j)) for j in 1:n], clocks)
end

function _split(x, reactions, known)
    laws = map(r -> _label(r, :delay), reactions)
    all(==(first(laws)), laws) || throw(
        ArgumentError(
            "the reactions that share the individuals leaving $x need the " *
                "same delay, as the share is decided when it ends; for a " *
                "delay that depends on the end, use a species for each end"
        )
    )
    shares = map(r -> _label(r, :share), reactions)
    _check_shares(x, shares)
    names = unique(_delay_name(x, r, Catalyst.getname(x)) for r in reactions)
    length(names) == 1 || throw(
        ArgumentError(
            "the reactions that share the individuals leaving $x have one " *
                "delay, so give them one `delay_name`"
        )
    )
    return _clock(x, collect(zip(reactions, shares)), only(names), known)
end

# Shares can be parameters, as in `p` and `1 - p`, which add up to 1 whatever
# value `p` has.
function _check_shares(x, shares)
    numbers = map(Catalyst.Symbolics.value, shares)
    total = Catalyst.Symbolics.value(Catalyst.Symbolics.simplify(sum(shares)))
    total isa Real && total ≈ 1 &&
        all(s -> !(s isa Real) || s >= 0, numbers) && return nothing
    throw(
        ArgumentError(
            "the shares of the individuals leaving $x are " *
                join(shares, ", ", " and ") * ", and have to add up to 1; " *
                "with parameters, write the last as 1 minus the others"
        )
    )
end

# What the names of a delay's rates start with, `I_to_R` unless given.
function _delay_name(x, r, default = _between_names(x, r.products))
    return Symbol(_label(r, :delay_name, default))
end
function _between_names(x, products)
    isempty(products) && return Symbol(Catalyst.getname(x), :_ends)
    return _between(x, first(products))
end

function _clock(x, ends, name, known)
    law = _label(first(first(ends)), :delay)
    from, to = _species(:from), _species(:to)
    values = linear_chain_rates(law, from, to)
    # The same delay can be used in several places, such as in every group.
    used = get!(known, name, law)
    used == law || throw(
        ArgumentError(
            "two different delays have rates named after `$name`; give each " *
                "its own `delay_name`"
        )
    )
    built = linear_chain_reactions(law, from, to; prefix = name)
    at(y) = findfirst(isequal(y), built.species)
    inside, exits = Tuple{Int, Int, Any}[], Tuple{Int, Any}[]
    for r in built.reactions
        i, j = at(only(r.substrates)), at(only(r.products))
        j === nothing ? push!(exits, (i, r.rate)) :
            push!(inside, (i, j, r.rate))
    end
    return _Clock(length(built.species), inside, exits, ends)
end

# The moves of the individuals who wait: one delay moves on and the others stay
# where they are.
function _add_waiting!(out, w::_Waiting, waiting)
    stage = CartesianIndices(Tuple(c.n for c in w.clocks))
    index = LinearIndices(stage)
    for s in stage, (l, clock) in enumerate(w.clocks)
        here = w.stages[index[s]]
        for (i, j, rate) in clock.inside
            s[l] == i || continue
            next = ntuple(m -> m == l ? j : s[m], length(w.clocks))
            push!(out, Reaction(rate, [here], [w.stages[index[next...]]]))
        end
        for (i, rate) in clock.exits, (r, share) in clock.ends
            s[l] == i || continue
            products, stoich = _entering(r.products, r.prodstoich, waiting)
            push!(
                out, Reaction(
                    rate * share, [here], _side(products), [1], _side(stoich)
                )
            )
        end
    end
    return nothing
end

_find(x, waiting) = findfirst(w -> isequal(w.species, x), waiting)
_side(x) = isempty(x) ? nothing : identity.(x)

# Whoever enters a species with a delay starts in its first stage.
function _entering(products, stoich, waiting)
    entered = map(products) do x
        k = _find(x, waiting)
        return k === nothing ? x : first(waiting[k].stages)
    end
    return collect(Any, entered), collect(Any, stoich)
end

# A reaction without a delay. An individual of a species with stages can be in
# any of them, so there is a copy of the reaction for each. Whoever is there
# before and after, as `I` in `S + I --> E + I`, keeps their stage.
function _add!(out, r, rate, waiting)
    places = [_find(x, waiting) for x in r.substrates]
    in_stages = findall(!isnothing, places)
    products, stoich = _entering(r.products, r.prodstoich, waiting)
    if !isempty(in_stages)
        r.only_use_rate && throw(
            ArgumentError(
                "`$r` takes individuals out of a species with a delay at a " *
                    "total rate; write it with `-->` and the rate of each " *
                    "individual"
            )
        )
        all(i -> isequal(r.substoich[i], 1), in_stages) || throw(
            ArgumentError(
                "`$r` takes two individuals of a species with a delay, who " *
                    "can be in different stages, which is not supported"
            )
        )
    end
    stages = [waiting[places[i]].stages for i in in_stages]
    for chosen in Iterators.product(stages...)
        left = collect(Any, r.substrates)
        right, counts = copy(products), copy(stoich)
        for (i, stage) in zip(in_stages, chosen)
            left[i] = stage
            _stay!(right, counts, r, r.substrates[i], stage)
        end
        _merge!(right, counts)
        push!(
            out, Reaction(
                rate, _side(left), _side(right), _side(r.substoich),
                _side(counts); r.only_use_rate, metadata = r.metadata
            )
        )
    end
    return nothing
end

# One individual of species `x` is still there after the reaction, in `stage`.
function _stay!(right, counts, r, x, stage)
    j = findfirst(isequal(x), r.products)
    j === nothing && return nothing
    if isequal(counts[j], 1)
        right[j] = stage
    else
        counts[j] -= 1
        push!(right, stage)
        push!(counts, 1)
    end
    return nothing
end

function _merge!(right, counts)
    for j in length(right):-1:2
        i = findfirst(isequal(right[j]), right[1:(j - 1)])
        i === nothing && continue
        counts[i] += counts[j]
        deleteat!(right, j)
        deleteat!(counts, j)
    end
    return nothing
end

function _rebuild(rs, reactions, waiting, totals, name)
    MT = Catalyst.ModelingToolkitBase
    species = mapreduce(vcat, Catalyst.species(rs)) do x
        k = _find(x, waiting)
        return k === nothing ? Any[x] : waiting[k].stages
    end
    given = filter(p -> Catalyst.getname(p) !== :waits, Catalyst.parameters(rs))
    rates = unique(
        p for w in waiting for c in w.clocks for (_, _, r) in
            [c.inside; [(0, 0, last(e)) for e in c.exits]]
            for p in Catalyst.Symbolics.get_variables(r) if MT.isparameter(p)
    )
    observed = [
        [e.lhs ~ _total(e.rhs, totals) for e in MT.observed(rs)];
        [w.species ~ totals[w.species] for w in waiting]
    ]
    starts = Dict{Any, Any}(MT.initial_conditions(rs))
    for w in waiting
        haskey(starts, w.species) || continue
        starts[first(w.stages)] = pop!(starts, w.species)
    end
    return Catalyst.complete(
        ReactionSystem(
            reactions, Catalyst.get_iv(rs), species, [given; rates]; name,
            observed, initial_conditions = starts,
            combinatoric_ratelaws = Catalyst.get_combinatoric_ratelaws(rs)
        )
    )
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
