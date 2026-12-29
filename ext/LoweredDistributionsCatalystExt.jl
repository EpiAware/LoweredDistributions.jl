module LoweredDistributionsCatalystExt

# Catalyst.jl bridge: the stages of a lowered delay as species and reactions.

import LoweredDistributions: linear_chain_reactions, lower,
    next_generation_matrices, reaction_system, _check_delayed,
    _check_only_reactions, _check_shares, _label
using LoweredDistributions: CTMC, Expectation, PhaseType, PiecewiseCTMC,
    _Stages, _moves, _network_counts, _single_start, _transient_states,
    linear_chain_rates
using Distributions: Distributions, Distribution, Erlang, Exponential, Gamma,
    scale, shape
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

# One delay that people in a species wait for: the stages they start in with the
# share in each, the moves between its stages and out of them, with rates that
# are parameters, and the reactions that happen at its end, each with the stage
# it leaves, its rate and the share of people it takes.
struct _Clock
    law::Any
    n::Int
    starts::Vector{Tuple{Int, Any}}
    inside::Vector{Tuple{Int, Int, Any}}
    exits::Vector{Tuple{Int, Any, Reaction, Any}}
end

# A species that delays leave. With several of them the first to end decides, so
# a stage holds one stage of each.
struct _Waiting
    species::Any
    stages::Vector{Any}
    clocks::Vector{_Clock}
end

# The stages that newcomers start in, with the share in each.
function _starts(w::_Waiting)
    index = LinearIndices(Tuple(c.n for c in w.clocks))
    return vec(
        map(Iterators.product((c.starts for c in w.clocks)...)) do chosen
            stage = w.stages[index[map(first, chosen)...]]
            return (stage, prod(last, chosen))
        end
    )
end

@doc raw"""
    lower(network::ReactionSystem; name = nameof(network))

Turn the delays written on the reactions of a Catalyst network into stages.

A delay is a label on a reaction whose rate is `waits`:

```julia
waits, E --> I, [delay = $(Gamma(2.0, 1.5))]
```

The result is an ordinary network, which Catalyst solves as an ODE, an SDE or
random jumps.
`waits` has no value, so a network that has not been lowered can't be solved.

A species that a delay leaves becomes one species for each stage, `E_1`, `E_2`
and so on, and `E` is their sum, as in `solution[network.E]`.
Whoever enters starts in the first stage, so starting numbers go on `E_1`.
With different delays for each `share`, the stages of the first reaction come
first, then those of the next, and each has a first stage of its own.
Stages stand for time spent in a state, so the network is one of a population.

# Labels

  - `delay`: the time from entering the species on the left to the reaction,
    as a distribution or its lowering.
    Several delays out of one species race, and the first to end decides.
    Its rates are parameters such as `E_to_I_rate1`, with the values that
    [`linear_chain_rates`](@ref) gives.
    The scale can be a parameter of the network, as in `Erlang(2, θ)`, and is
    then the parameter in place of the rates.
    `Gamma` and `Exponential` take one with `check_args = false`.
  - `share`: the share of people who take this reaction.
    The shares out of one species add up to 1.
    With the same delay on each reaction, people are split when it ends.
    With different delays they are split on the way in, and each waits for the
    delay of their own way out.
    A share can be a parameter, as in `p` and `1 - p`, and `p` must then be
    between 0 and 1, which is not checked.
  - `delay_name`: what the names of the rates start with, such as `"latent"`.
    The same delay can have one name in several places, such as in every age
    group, and then has one set of rates.
  - `keep_stage`: for a reaction without a delay between two species with the
    same delay.
    With `true` people carry on where they were, as when they move to another
    place, and with `false` they start again.

# Arguments

  - `network`: a `ReactionSystem` that holds reactions only.

# Keyword Arguments

  - `name`: the name of the new network.

# Examples

```jldoctest
using LoweredDistributions, Distributions, Catalyst

seir = @reaction_network begin
    b / N, S + I --> E + I
    waits, E --> I, [delay = $(Gamma(2.0, 1.5))]
    waits, I --> R, [delay = $(Exponential(5.0))]
end
reactions(lower(seir))

# output

4-element Vector{Reaction}:
 b / N, S + I_1 --> E_1 + I_1
 E_to_I_rate1, E_1 --> E_2
 E_to_I_rate2, E_2 --> I_1
 I_to_R_rate1, I_1 --> R
```

# See also

  - [`linear_chain_reactions`](@ref LoweredDistributions.linear_chain_reactions):
    the stages of one delay, to build a network by hand.
"""
function lower(rs::ReactionSystem; name::Symbol = nameof(rs))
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
    shares = map(r -> _label(r, :share), reactions)
    _check_shares(x, shares)
    laws = map(r -> _label(r, :delay), reactions)
    all(law -> _same_law(law, first(laws)), laws) ||
        return _side_by_side(x, reactions, laws, shares, known)
    names = unique(_delay_name(x, r, Catalyst.getname(x)) for r in reactions)
    length(names) == 1 || throw(
        ArgumentError(
            "the reactions that share the individuals leaving $x have one " *
                "delay, so give them one `delay_name`"
        )
    )
    return _clock(x, collect(zip(reactions, shares)), only(names), known)
end

# Each end has a delay of its own, so newcomers are split on the way in. The
# stages are those of every delay side by side.
function _side_by_side(x, reactions, laws, shares, known)
    ways = map(reactions) do r
        return _clock(x, [(r, 1)], _delay_name(x, r), known)
    end
    before = cumsum([0; [way.n for way in ways[1:(end - 1)]]])
    parts = zip(before, ways, shares)
    return _Clock(
        Any[laws; shares], sum(way -> way.n, ways),
        [(k + i, p * q) for (k, w, p) in parts for (i, q) in w.starts],
        [(k + i, k + j, r) for (k, w, _) in parts for (i, j, r) in w.inside],
        [(k + i, e...) for (k, w, _) in parts for (i, e...) in w.exits]
    )
end

# Shares can be parameters, as in `p` and `1 - p`, which add up to 1 whatever
# value `p` has.
function _check_shares(x, shares)
    numbers = map(Catalyst.Symbolics.value, shares)
    total = Catalyst.Symbolics.value(Catalyst.Symbolics.simplify(sum(shares)))
    total isa AbstractFloat && (total = round(total; digits = 10))
    total isa Real && total ≈ 1 &&
        all(s -> !(s isa Real) || s >= 0, numbers) && return nothing
    throw(
        ArgumentError(
            "the shares of the individuals leaving $x are " *
                join(shares, ", ", " and ") * ", which add up to $total and " *
                "not to 1; with parameters, write the last as 1 minus the " *
                "others"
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
    _is_symbolic(law) && return _symbolic_clock(law, ends)
    from, to = _species(:from), _species(:to)
    values = linear_chain_rates(law, from, to)
    # The same delay can be used in several places, such as in every group.
    used = get!(known, name, law)
    _same_law(used, law) || throw(
        ArgumentError(
            "two different delays have rates named after `$name`; give each " *
                "its own `delay_name`"
        )
    )
    built = linear_chain_reactions(law, from, to; prefix = name)
    at(y) = findfirst(isequal(y), built.species)
    inside, leaves = Tuple{Int, Int, Any}[], Tuple{Int, Any}[]
    for r in built.reactions
        i, j = at(only(r.substrates)), at(only(r.products))
        j === nothing ? push!(leaves, (i, r.rate)) :
            push!(inside, (i, j, r.rate))
    end
    return _Clock(
        law, length(built.species), [(1, 1)], inside, _exits_to(leaves, ends)
    )
end

# A delay whose scale is a parameter of the network, as in `Erlang(2, θ)`. Its
# stages are known when their number is, and the scale is then the only
# parameter.
function _is_symbolic(law)
    law isa Distribution || return false
    return any(p -> !(_plain(p) isa Number), Distributions.params(law))
end
_plain(x) = Catalyst.Symbolics.value(x)
_same_law(a, b) = _is_symbolic(a) || _is_symbolic(b) ?
    typeof(a) == typeof(b) &&
    all(map(isequal, Distributions.params(a), Distributions.params(b))) : a == b

function _symbolic_clock(law, ends)
    k = _n_stages(law)
    k isa Real && isinteger(k) && k >= 1 || throw(
        ArgumentError(
            "only the scale of a delay can be a parameter of the network, " *
                "with a whole number as its shape, as in `Erlang(2, θ)`; " *
                "got `$law`"
        )
    )
    n, rate = Int(k), 1 / scale(law)
    return _Clock(
        law, n, [(1, 1)], [(i, i + 1, rate) for i in 1:(n - 1)],
        _exits_to([(n, rate)], ends)
    )
end
_exits_to(leaves, ends) =
    [(i, rate, r, share) for (i, rate) in leaves for (r, share) in ends]
_n_stages(::Exponential) = 1
_n_stages(law::Union{Erlang, Gamma}) = _plain(shape(law))
_n_stages(law) = nothing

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
        for (i, rate, r, share) in clock.exits
            s[l] == i || continue
            for (right, counts, part) in
                _entering(r.products, r.prodstoich, waiting)
                push!(
                    out, Reaction(
                        rate * share * part, [here], _side(right), [1],
                        _side(counts)
                    )
                )
            end
        end
    end
    return nothing
end

_find(x, waiting) = findfirst(w -> isequal(w.species, x), waiting)
_side(x) = isempty(x) ? nothing : identity.(x)

# Whoever enters a species with a delay starts in its first stage, or is split
# between the first stages of delays that are side by side. There is then a copy
# of the reaction for each, with its share of the rate.
function _entering(products, stoich, waiting)
    choices = map(products, stoich) do x, count
        k = _find(x, waiting)
        k === nothing && return [(x, 1)]
        starts = _starts(waiting[k])
        length(starts) == 1 || isequal(count, 1) || throw(
            ArgumentError(
                "a reaction adds $count individuals of $x at once, who can " *
                    "start on different ways out of it, which is not supported"
            )
        )
        return starts
    end
    return map(vec(collect(Iterators.product(choices...)))) do chosen
        right = collect(Any, map(first, chosen))
        return right, collect(Any, stoich), prod(last, chosen; init = 1)
    end
end

# A reaction without a delay. An individual of a species with stages can be in
# any of them, so there is a copy of the reaction for each. Whoever is there
# before and after, as `I` in `S + I --> E + I`, keeps their stage.
function _add!(out, r, rate, waiting)
    places = [_find(x, waiting) for x in r.substrates]
    in_stages = findall(!isnothing, places)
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
    move = _moved(r, waiting)
    stages = [waiting[places[i]].stages for i in in_stages]
    for chosen in Iterators.product(map(eachindex, stages)...)
        left = collect(Any, r.substrates)
        right, counts = collect(Any, r.products), collect(Any, r.prodstoich)
        for (i, s, at) in zip(in_stages, chosen, stages)
            left[i] = at[s]
            _stay!(right, counts, r, r.substrates[i], at[s])
            move === nothing || move.from != i ||
                (right[move.to] = move.stages[s])
        end
        for (into, n, part) in _entering(right, counts, waiting)
            _merge!(into, n)
            push!(
                out, Reaction(
                    rate * part, _side(left), _side(into), _side(r.substoich),
                    _side(n); r.only_use_rate, metadata = r.metadata
                )
            )
        end
    end
    return nothing
end

# Who leaves one species with a delay for another and keeps their stage, as when
# someone moves house in the middle of an infection, or `nothing`. When the two
# delays differ whoever arrives starts the new one. When they are the same it
# could be either, so the reaction has to say.
function _moved(r, waiting)
    others(xs, ys) = findall(xs) do x
        return _find(x, waiting) !== nothing && !any(isequal(x), ys)
    end
    leave = others(r.substrates, r.products)
    enter = others(r.products, r.substrates)
    keep = _label(r, :keep_stage)
    if length(leave) == 1 && length(enter) == 1 &&
            isequal(r.prodstoich[only(enter)], 1)
        a = waiting[_find(r.substrates[only(leave)], waiting)]
        b = waiting[_find(r.products[only(enter)], waiting)]
        same = length(a.clocks) == length(b.clocks) &&
            all(map((c, d) -> _same_law(c.law, d.law), a.clocks, b.clocks))
        keep === true && same &&
            return (; from = only(leave), to = only(enter), b.stages)
        keep === nothing && same && throw(
            ArgumentError(
                "`$r` joins two species with the same delay; label it " *
                    "`keep_stage = true` if individuals carry on where they " *
                    "were, as when they move, or `keep_stage = false` if " *
                    "they start again"
            )
        )
    end
    keep === true && throw(
        ArgumentError(
            "`keep_stage` is for a reaction that takes one individual from " *
                "one species to another with the same delay, which `$r` is not"
        )
    )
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
            [c.inside; [(0, 0, e[2]) for e in c.exits]]
            for p in Catalyst.Symbolics.get_variables(r) if MT.isparameter(p)
    )
    observed = [
        [e.lhs ~ _total(e.rhs, totals) for e in MT.observed(rs)];
        [w.species ~ totals[w.species] for w in waiting]
    ]
    starts = Dict{Any, Any}(MT.initial_conditions(rs))
    for w in waiting
        haskey(starts, w.species) || continue
        here = pop!(starts, w.species)
        for (stage, part) in _starts(w)
            starts[stage] = here * part
        end
    end
    return Catalyst.complete(
        ReactionSystem(
            reactions, Catalyst.get_iv(rs), species, unique([given; rates]);
            name,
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

@doc raw"""
    lower(network::ReactionSystem, Expectation; values, max_delay,
        cutoff = 1e-3, width = 1)

Give the expected number of people who enter each species of a Catalyst network
on each day, as one operator for each species.

`daily.E`, for the species people enter when infected, takes contact on each day
relative to usual and gives new infections.
Every other operator, such as `daily.H`, takes the counts of new infections and
gives the counts of those who enter its species.

The delays are used as they are, with no stages.
The network is an ODE in all but the steps: the counts are an approximation in
which people are spread evenly over each step, and it closes in on the ODE as
`width` gets smaller.

# Arguments

  - `network`: a `ReactionSystem` with delays as [`lower`](@ref) reads them, and
    infection written as `S + I --> E + I` or `S + I --> 2I`.
    Several species can infect, and there can be several groups, each with
    susceptible people of its own.
    The species of the groups start their names the same, as `E_child` and
    `E_adult` do, and share one operator, `daily.E`, whose counts have a row for
    each group in the order of the reactions of infection.
    A reaction with a plain rate is an exponential delay.
    Nobody can come back to a species, and only infection takes from the
    susceptible people.

# Keyword Arguments

  - `values`: a number for each parameter and for the susceptible people at the
    start, as pairs or a named tuple.
    Without it the result is a function of the values, which reads the network
    once and is the one to use in a fit.
  - `max_delay`: the longest time from infection that is followed, in the unit
    of the delays.
    Without it, the time that leaves out a share `cutoff` of each delay.
  - `cutoff`: the share of people who can still be on their way after
    `max_delay` before it is an error, or `nothing` to allow any.
  - `width`: the length of a step, in the unit of the delays.

# Returns

A named tuple.
The first operator is a `Recurrence`, called as
`daily.E(contact; history = first_cases)`.
`contact` has a number for each day after the first cases, or is one number for
them all with `stop` as how many.
The people in `history` are on top of the susceptible ones.
The others are `Convolution`s, and want the first cases too, as in
`daily.H([first_cases; infected])`.

# Examples

```jldoctest
using LoweredDistributions, Distributions, Catalyst
using CensoredDistributions, ComposableRecurrences, ComposedDistributions
using LoweredDistributions: Expectation

seihr = @reaction_network begin
    b, S + I --> E + I
    waits, E --> I, [delay = $(Gamma(2.0, 1.5))]
    waits, I --> H, [delay = $(Gamma(2.0, 3.0)), share = 0.1]
    waits, I --> R, [delay = $(Gamma(3.0, 1.6)), share = 0.9]
end
daily = lower(
    seihr, Expectation; values = [:S => 4990, :b => 9.5e-5], max_delay = 60
)
# 0.6 is a day with 40% less contact than usual.
contact = [30 <= day < 60 ? 0.6 : 1.0 for day in 2:80]
infected = daily.E(contact; history = [10.0])
admitted = daily.H([10.0; infected])
round.(Int, (sum(infected), sum(admitted)))

# output

(3342, 309)
```
"""
lower(network::ReactionSystem, ::Type{Expectation}; kwargs...) =
    _network_counts(network; kwargs...)

end
