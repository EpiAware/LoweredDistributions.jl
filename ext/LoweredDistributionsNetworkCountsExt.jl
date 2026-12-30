module LoweredDistributionsNetworkCountsExt

# The expected new entries into each species of a Catalyst network by day, as
# operators of ComposableRecurrences.
#
# The network is read once, into the reactions that infect and what follows
# them. Someone who enters a species waits there for one delay, for the first
# of several, or for one drawn by its share, and then goes on. From that and
# numbers for the parameters come the kernels: the entries into each species by
# the days since infection, and the days on which someone infects others.

# CensoredDistributions is needed for `delay_masses` of a continuous delay.
# Without it, ComposableRecurrences gives an error for one.
# ConvolvedDistributions loads with it and with ComposedDistributions, so the
# message in `_network_counts` doesn't ask for it.

import LoweredDistributions: _network_counts
using LoweredDistributions: Expectation, lower, primal, _check_delayed,
    _check_only_reactions, _check_shares, _label
using Catalyst: Catalyst, ReactionSystem
using ComposableRecurrences: Convolution, Depletion, PerStratum, Recurrence,
    delay_lags, delay_masses
using ComposedDistributions: Compete
using ConvolvedDistributions: GaussLegendre, integrate
using EpiAwareADTools: ccdf_ad_safe
using Distributions: Distribution, Erlang, Exponential, Gamma, params,
    scale, shape, std

const Sym = Catalyst.Symbolics

# --- What is read from the network --------------------------------------------

# One way out of a species: the delay, its share, or `nothing` when the ways
# race, and the stay in the species that it leads to.
struct _Way{D, P, N}
    delay::D
    share::P
    next::N
end
# Someone in the species `name`, with the ways out, none in the last one.
struct _Stay{name, W <: Tuple}
    ways::W
end
_Stay{name}(ways::W) where {name, W} = _Stay{name, W}(ways)
_name(::_Stay{name}) where {name} = name

# A delay with a scale that is worked out from the parameters.
struct _Scaled{D, K, F}
    shape::K
    scale::F
end
_Scaled{D}(shape::K, scale::F) where {D, K, F} = _Scaled{D, K, F}(shape, scale)
_law(d::Distribution, v) = d
_law(d::_Scaled{Gamma}, v) = Gamma(d.shape, d.scale(v))
_law(d::_Scaled{Exponential}, v) = Exponential(d.scale(v))

# People of group `from` infect those of group `into` at `rate` for each pair,
# while they are in the species at the places `at` of their course.
struct _Infection{into, from, at, F}
    rate::F
end
_Infection{into, from, at}(rate::F) where {into, from, at, F} =
    _Infection{into, from, at, F}(rate)

# The whole network. `inputs` names the numbers it needs, `names` the operators,
# and `places` says where in a course each of them is.
struct _Counts{inputs, names, places, C <: Tuple, P <: Tuple, I <: Tuple, D, O}
    courses::C
    pools::P
    infections::I
    defaults::D
    options::O
end

# --- Kernels, given numbers ---------------------------------------------------

struct _Grid{W <: Real}
    lags::Int
    width::W
end
_masses(law, grid) = delay_masses(law, grid.lags; grid.width)
_then(::Nothing, masses, grid) = masses
_then(at, masses, grid) = delay_masses((at, masses), grid.lags)

# The masses of each way out of a species, on the lags since someone entered.
_ways_out(stay::_Stay, v, grid) = _ways_out(stay.ways, v, grid)
_ways_out(ways::Tuple{_Way}, v, grid) =
    (_masses(_law(only(ways).delay, v), grid),)
_ways_out(ways::Tuple{}, v, grid) = ()
function _ways_out(ways::Tuple{_Way, _Way, Vararg}, v, grid)
    laws = map(way -> _law(way.delay, v), ways)
    if first(ways).share === nothing
        race = lower(
            _race(laws), Expectation;
            max_delay = (grid.lags - 1) * grid.width, cutoff = nothing,
            grid.width
        )
        return map(op -> op.kernel, Tuple(race))
    end
    return map(ways, laws) do way, law
        return way.share(v) .* _masses(law, grid)
    end
end
# The names are part of the type, so they are made when it compiles.
@generated function _race(laws::NTuple{n, Any}) where {n}
    names = ntuple(k -> Symbol(:cause_, k), n)
    return :(Compete{$names}(laws))
end

# The species of a course, depth first with the first one in front, and the
# entries into each of the others, as the masses on the lags since infection.
# Both are written out from the type of the course. A function that called
# itself for each species would leave Julia to guess at the types of a longer
# course.
@generated function _stays(course::_Stay)
    return Expr(:tuple, first.(_walk(course))...)
end
@generated function _entries(course::_Stay, v, grid)
    code, found = Expr[], _walk(course)
    for (k, (stay, before, way)) in enumerate(found)
        # `before` is the place of the species that someone comes from.
        entry, masses = Symbol(:entry_, k), Symbol(:masses_, k)
        k == 1 || push!(
            code,
            :(
                $entry = _then(
                    $(before == 1 ? nothing : Symbol(:entry_, before)),
                    $(Symbol(:masses_, before))[$way], grid
                )
            )
        )
        push!(code, :($masses = _ways_out($stay, v, grid)))
    end
    entries = [Symbol(:entry_, k) for k in 2:length(found)]
    return Expr(:block, code..., Expr(:tuple, entries...))
end
function _walk(::Type{S}) where {S <: _Stay}
    found = Tuple{Any, Int, Int}[]
    _walk!(found, S, :course, 0, 0)
    return found
end
function _walk!(found, S, stay, before, way)
    push!(found, (stay, before, way))
    here = length(found)
    for (j, W) in enumerate(fieldtypes(fieldtype(S, :ways)))
        next = :($stay.ways[$j].next)
        _walk!(found, fieldtype(W, :next), next, here, j)
    end
    return nothing
end

# The time spent in a species on each lag since its entry. The entry is spread
# over a step, and the time is counted over a step, so it is the chance of still
# being there against a triangle: up over the step before, down over the next.
function _time_in(stay::_Stay, v, grid)
    laws = map(way -> _law(way.delay, v), stay.ways)
    shares = map(stay.ways) do way
        return way.share === nothing ? nothing : way.share(v)
    end
    still_there(t) = _survival(laws, shares, t)
    w, parts = grid.width, _panels(laws, grid.width)
    falls = map(1:grid.lags) do n
        return _integral(t -> still_there(t) * (n - t / w), n, w, parts)
    end
    rises = map(1:(grid.lags - 1)) do n
        return _integral(t -> still_there(t) * (t / w - n + 1), n, w, parts)
    end
    return [n == 1 ? falls[1] : falls[n] + rises[n - 1] for n in 1:grid.lags]
end
_survival(laws, ::Tuple{Nothing, Vararg{Nothing}}, t) =
    prod(map(d -> ccdf_ad_safe(d, t), laws))
_survival(laws, shares, t) =
    sum(map((d, p) -> p * ccdf_ad_safe(d, t), laws, shares))

# The integral over step `n`, in parts no wider than the narrowest delay is
# spread. The chance can leave 1 with an infinite slope at time 0, which
# `t = x^2` takes out.
function _integral(f::F, n, w, parts) where {F}
    ends(k) = w * (n - 1 + k / parts)
    total = n == 1 ?
        integrate(_RULE, x -> 2 * x * f(x^2), zero(w), sqrt(ends(1))) :
        integrate(_RULE, f, ends(0), ends(1))
    for k in 2:parts
        total += integrate(_RULE, f, ends(k - 1), ends(k))
    end
    return total
end
const _RULE = GaussLegendre(; n = 16)
function _panels(laws, width)
    spread = minimum(map(d -> primal(std(d)), laws))
    return clamp(ceil(Int, min(width / spread, 200.0)), 1, 200)
end

# The time spent at the places `at`, all of the same species, since infection.
function _infectious(course, entries, ::Val{at}, v, grid) where {at}
    stay = _stays(course)[first(at)]
    here = _time_in(stay, v, grid)
    first(at) == 1 && return here
    entered = reduce(+, map(k -> entries[k - 1], at))
    return _then(entered, here, grid)
end

# --- The operators ------------------------------------------------------------

function (counts::_Counts{inputs, names, places})(
        values
    ) where {inputs, names, places}
    v = _inputs(Val(inputs), counts.defaults, _named(values))
    grid = _grid(counts, v)
    entries = map(c -> _entries(c, v, grid), counts.courses)
    _check_all_end(counts, entries)
    pools = map(pool -> pool(v), counts.pools)
    later = map(places) do at
        kernels = map(e -> reduce(+, map(k -> e[k - 1], at)), entries)
        return Convolution(_rows(kernels))
    end
    first_species = _infections(counts, entries, pools, v, grid)
    return NamedTuple{names}((first_species, later...))
end
_rows(kernels::Tuple{Any}) = only(kernels)
_rows(kernels::Tuple) = PerStratum(collect(kernels))

# Each group infects at a rate for each pair of people, for as long as its
# kernel says. `rates[into, from]` is that rate times the susceptibles, summed
# over the species that infect.
function _infections(counts, entries, pools, v, grid)
    rates = _rates(counts, pools, v)
    kernels = map(_each_group(pools)) do from
        return _group_kernel(counts, entries, from, v, grid)
    end
    return _recurrence(rates, kernels, pools)
end
function _recurrence(rates, kernels::Tuple{Any}, pools)
    k, N = only(rates) .* only(kernels), only(pools)
    return Recurrence(
        k[2:end]; same_day = k[1],
        modifiers = (Depletion(N; pools = (S = N,)),)
    )
end
function _recurrence(rates, kernels::Tuple, pools)
    N = PerStratum(collect(promote(pools...)))
    return Recurrence(
        PerStratum(collect(map(k -> k[2:end], kernels)));
        same_day = PerStratum(collect(map(first, kernels))),
        coupling = rates, modifiers = (Depletion(N; pools = (S = N,)),)
    )
end
function _rates(counts, pools, v)
    T = promote_type(eltype(v), map(typeof, pools)...)
    G = length(pools)
    each = map(counts.infections) do infection
        into, from = _pair(infection)
        return infection.rate(v) * pools[into], into, from
    end
    return T[
        sum(e -> e[2] == g && e[3] == h ? T(e[1]) : zero(T), each)
            for g in 1:G, h in 1:G
    ]
end
_pair(::_Infection{into, from}) where {into, from} = into, from
_places(::_Infection{into, from, at}) where {into, from, at} = Val(at)

# The infections by people of group `from`, and those of group `into` among
# them. Both are in the types, so they are picked when this compiles, and the
# type of the result is known.
@generated _each_group(::NTuple{n, Any}) where {n} = ntuple(Val, n)
@generated function _by(infections::Tuple, ::Val{from}) where {from}
    return _pick(I -> last(_groups_of(I)) == from, infections)
end
@generated function _of(infections::Tuple, ::Val{into}) where {into}
    return _pick(I -> first(_groups_of(I)) == into, infections)
end
_groups_of(::Type{<:_Infection{into, from}}) where {into, from} = into, from
function _pick(keep, infections)
    found = findall(keep, collect(fieldtypes(infections)))
    return Expr(:tuple, (:(infections[$k]) for k in found)...)
end

# The kernel of a group that infects from several species weighs them by their
# rates, which have to be in the same proportion for everyone it infects.
function _group_kernel(counts, entries, ::Val{from}, v, grid) where {from}
    mine = _by(counts.infections, Val(from))
    entered = entries[from]
    return _kernel_from(mine, counts.courses[from], entered, v, grid)
end
_kernel_from(::Tuple{}, course, entries, v, grid) = zero(first(entries))
function _kernel_from(mine::Tuple, course, entries, v, grid)
    pair = _of(mine, _into(first(mine)))
    _is_alone(pair) &&
        return _infectious(course, entries, _places(only(pair)), v, grid)
    rates = map(i -> i.rate(v), pair)
    total = sum(rates)
    _check_proportions(mine, pair, total, v)
    parts = map(pair, rates) do i, rate
        return (rate / total) .*
            _infectious(course, entries, _places(i), v, grid)
    end
    return reduce(+, parts)
end
_is_alone(::Tuple{Any}) = true
_is_alone(::Tuple) = false
_into(::_Infection{into}) where {into} = Val(into)
function _check_proportions(mine, first_pair, total, v)
    map(mine) do i
        all_into = sum(map(j -> primal(j.rate(v)), _of(mine, _into(i))))
        same = map(first_pair) do j
            return _places(j) === _places(i) && isapprox(
                primal(i.rate(v)) / all_into, primal(j.rate(v) / total);
                rtol = 1.0e-8
            )
        end
        any(same) || throw(
            ArgumentError(
                "a group that infects from several species has to be as much " *
                    "more infectious in one than in another for every group " *
                    "it infects"
            )
        )
    end
    return nothing
end

# --- Numbers and lags ---------------------------------------------------------

_named(values::NamedTuple) = values
_named(values) = NamedTuple(_key(first(p)) => last(p) for p in pairs_of(values))
pairs_of(values::AbstractDict) = pairs(values)
pairs_of(values) = values
_key(name::Symbol) = name
_key(x) = Symbol(Catalyst.getname(x))

function _inputs(::Val{inputs}, defaults, values) where {inputs}
    all_values = merge(defaults, values)
    absent = filter(n -> !haskey(all_values, n), inputs)
    isempty(absent) || throw(
        ArgumentError(
            "give a number for $(join(absent, ", ", " and ")) in `values`"
        )
    )
    strange = filter(n -> !(n in inputs), keys(values))
    isempty(strange) || throw(
        ArgumentError(
            "$(join(strange, ", ", " and ")) in `values` is not a number " *
                "that the counts read; they read $(join(inputs, ", ", " and "))"
        )
    )
    odd = filter(n -> !(all_values[n] isa Real), inputs)
    isempty(odd) || throw(
        ArgumentError(
            "$(join(odd, ", ", " and ")) in `values` has to be a number"
        )
    )
    return collect(promote(map(n -> float(all_values[n]), inputs)...))
end

function _grid(counts, v)
    (; max_delay, cutoff, width) = counts.options
    w = float(width)
    max_delay === nothing ||
        return _Grid(1 + ceil(Int, max_delay / w - 1.0e-9), w)
    lags = maximum(c -> _longest(c, v, cutoff, w), counts.courses)
    return _Grid(max(lags, 2), w)
end
_longest(stay::_Stay, v, cutoff, width) = maximum(
    map(stay.ways) do way
        own = delay_lags(_law(way.delay, v); cutoff, width)
        return own + _longest(way.next, v, cutoff, width)
    end; init = 0
)::Int

# Everyone has reached the end of their course within the lags, but for the
# share `cutoff`.
function _check_all_end(counts, entries)
    (; cutoff, max_delay) = counts.options
    cutoff === nothing && return nothing
    map((c, e) -> _check_ends(c, e, cutoff, max_delay), counts.courses, entries)
    return nothing
end
function _check_ends(course, entries, cutoff, max_delay)
    # `map` over tuples keeps the type of each stay, which Enzyme needs.
    ended = sum(
        map(Base.tail(_stays(course)), entries) do stay, masses
            return isempty(stay.ways) ? Float64(primal(sum(masses))) : 0.0
        end
    )
    ended >= 1 - 2 * cutoff || throw(
        ArgumentError(
            "$(round(100 * (1 - ended); digits = 1))% of the people who " *
                "enter $(_name(course)) have not reached the end of " *
                "their course after `max_delay = $max_delay`; give a " *
                "longer one, or `cutoff = nothing` to leave them out"
        )
    )
    return nothing
end

# --- Reading the network ------------------------------------------------------

function _network_counts(
        rs::ReactionSystem; values = nothing,
        max_delay = nothing, cutoff = 1.0e-3, width = 1
    )
    max_delay === nothing && cutoff === nothing && throw(
        ArgumentError(
            "`cutoff = nothing` leaves out what comes after `max_delay`, so " *
                "it needs one"
        )
    )
    counts = _read(rs, (; max_delay, cutoff, width))
    return values === nothing ? counts : counts(values)
end

function _read(rs, options)
    _check_only_reactions(rs)
    reactions = Catalyst.reactions(rs)
    infect = filter(_infects, reactions)
    isempty(infect) && _refuse(
        "no reaction infects anyone; write infection as `S + I --> E + I`"
    )
    roles = map(_roles, infect)
    pools = unique(r.pool for r in roles)
    others = filter(!_infects, reactions)
    foreach(r -> _check_other(r, pools), others)

    enters = map(pools) do pool
        into = unique(r.enter for r in roles if isequal(r.pool, pool))
        length(into) == 1 || _refuse(
            "people infected out of $(_symbol(pool)) go to " *
                "$(join(map(_symbol, into), " and ")); " *
                "they need one species to start in"
        )
        return only(into)
    end
    allunique(enters) || _refuse(
        "two groups of susceptible people go to one species when infected, " *
            "so whom they infect can't be told apart; use one for each"
    )
    symbols = _Symbols(
        rs, unique([pools; Catalyst.parameters(rs); _in_labels(others)])
    )
    courses = Tuple(_course(x, others, [], symbols) for x in enters)
    infections = Tuple(
        _infection(r, role, pools, courses, symbols)
            for (r, role) in zip(infect, roles)
    )
    names, places = _operators(courses)
    sizes = map(p -> symbols(p, "the size of $(_symbol(p))"), Tuple(pools))
    # A parameter that no rate or delay reads needs no number.
    inputs = Tuple(map(_symbol, symbols.all))
    unread = [n for n in inputs if !(n in symbols.read)]
    defaults = merge(
        NamedTuple(n => NaN for n in unread), _defaults(rs, inputs)
    )
    return _Counts{
        inputs, names, places, typeof(courses), typeof(sizes),
        typeof(infections), typeof(defaults), typeof(options),
    }(courses, sizes, infections, defaults, options)
end

_symbol(x) = Symbol(Catalyst.getname(x))
@noinline _refuse(text) = throw(ArgumentError(text))
_has(xs, x) = any(isequal(x), xs)

# The parameters inside delays and shares, which Catalyst does not list.
function _in_labels(reactions)
    written = Any[]
    for r in reactions
        law, share = _label(r, :delay), _label(r, :share)
        law isa Distribution && append!(written, params(law))
        share === nothing || push!(written, share)
    end
    found = Any[]
    foreach(x -> append!(found, Sym.get_variables(x)), written)
    return filter(Catalyst.ModelingToolkitBase.isparameter, found)
end

# Turns an expression into a function of all the numbers, in the order of `all`.
struct _Symbols
    network::ReactionSystem
    all::Vector{Any}
    read::Set{Symbol}
end
function _Symbols(rs, xs)
    known = filter(x -> _symbol(x) !== :waits, xs)
    return _Symbols(rs, collect(Any, known), Set{Symbol}())
end
function (symbols::_Symbols)(x, what)
    for y in Sym.get_variables(x)
        _has(symbols.all, y) && (push!(symbols.read, _symbol(y)); continue)
        isequal(y, Catalyst.get_iv(symbols.network)) && _refuse(
            "$what depends on time; leave that out of the network and give " *
                "it to the operator for infections, as contact on each day " *
                "relative to usual"
        )
        _refuse(
            "$what depends on how many are in $(_symbol(y)) now, which " *
                "expected counts don't hold; write a number in its place, " *
                "such as the size of the population"
        )
    end
    # Without its source code, which Enzyme can't follow next to numbers that
    # are fitted.
    return Sym.RuntimeGeneratedFunctions.drop_expr(
        Sym.build_function(x, symbols.all; expression = Val(false))
    )
end

function _defaults(rs, inputs)
    known = Catalyst.ModelingToolkitBase.initial_conditions(rs)
    found = Pair{Symbol, Float64}[]
    for (x, value) in known
        number = Sym.value(value)
        number isa Real && _symbol(x) in inputs &&
            push!(found, _symbol(x) => number)
    end
    return NamedTuple(found)
end

# --- What each reaction does --------------------------------------------------

# `S + I --> E + I` infects, and so does `S + I --> 2I`, where those infected
# are infectious at once.
_after(r, x) = sum(
    j -> isequal(r.products[j], x) ? r.prodstoich[j] : 0,
    eachindex(r.products); init = 0
)
function _infects(r)
    _label(r, :delay) === nothing && length(r.substrates) == 2 || return false
    return all(isequal(1), r.substoich) &&
        count(x -> _after(r, x) > 0, r.substrates) == 1
end
function _roles(r)
    i = _after(r, r.substrates[1]) > 0 ? 1 : 2
    by, pool = r.substrates[i], r.substrates[3 - i]
    left = map(r.products, r.prodstoich) do x, n
        return isequal(x, by) ? n - 1 : n
    end
    sum(left) == 1 || _refuse(
        "`$r` has to put the one person infected in one species"
    )
    return (; pool, by, enter = r.products[findfirst(==(1), left)])
end

function _check_other(r, pools)
    for x in [r.substrates; r.products]
        _has(pools, x) && _refuse(
            "`$r` changes $(_symbol(x)) other than by infection, which " *
                "expected counts can't follow"
        )
    end
    _label(r, :delay) === nothing || _check_delayed(r)
    one_each = length(r.substrates) == length(r.products) == 1 &&
        isequal(only(r.substoich), 1) && isequal(only(r.prodstoich), 1)
    one_each && !isequal(only(r.substrates), only(r.products)) || _refuse(
        "expected counts follow one person from species to species, and " *
            "`$r` is not one person moving on"
    )
    return nothing
end

# The course of someone who enters `x`, who has come through `before`.
function _course(x, reactions, before, symbols)
    _has(before, x) && _refuse(
        "people can come back to $(_symbol(x)), and expected counts need " *
            "a course that ends"
    )
    mine = filter(r -> isequal(only(r.substrates), x), reactions)
    shares = map(r -> _label(r, :share), mine)
    if any(!isnothing, shares)
        any(isnothing, shares) && _refuse(
            "some reactions out of $(_symbol(x)) have a `share` and others " *
                "race; give each a `share`, or none"
        )
        _check_shares(x, shares)
    end
    ways = map(mine, shares) do r, share
        next = _course(only(r.products), reactions, [before; x], symbols)
        chance = share === nothing ? nothing :
            symbols(share, "the share of `$r`")
        return _Way(_delay(r, symbols), chance, next)
    end
    length(ways) == 1 && any(!isnothing, shares) &&
        return _Stay{_symbol(x)}((_Way(ways[1].delay, nothing, ways[1].next),))
    return _Stay{_symbol(x)}(Tuple(ways))
end

function _delay(r, symbols)
    law = _label(r, :delay)
    # Leaving at a rate is an exponential delay.
    law === nothing && return _Scaled{Exponential}(
        nothing, symbols(1 / r.rate, "the rate of `$r`")
    )
    law isa Distribution || _refuse(
        "the delay of `$r` has to be a distribution, not a " *
            "$(nameof(typeof(law)))"
    )
    all(p -> Sym.value(p) isa Number, params(law)) && return law
    what = "the delay of `$r`"
    law isa Exponential &&
        return _Scaled{Exponential}(nothing, symbols(scale(law), what))
    k = law isa Union{Erlang, Gamma} ? Sym.value(shape(law)) : nothing
    k isa Real || _refuse(
        "only the scale of a delay can be a parameter, as in " *
            "`Erlang(2, θ)`; got `$law`"
    )
    return _Scaled{Gamma}(k, symbols(scale(law), what))
end

function _infection(r, role, pools, courses, symbols)
    into = findfirst(isequal(role.pool), pools)
    at = map(courses) do course
        return Tuple(
            findall(s -> _name(s) === _symbol(role.by), collect(_stays(course)))
        )
    end
    from = findall(!isempty, collect(at))
    isempty(from) &&
        _refuse("nobody who is infected reaches $(_symbol(role.by))")
    length(from) == 1 || _refuse(
        "$(_symbol(role.by)) is reached from more than one group; use one " *
            "for each"
    )
    places = at[only(from)]
    isempty(_stays(courses[only(from)])[first(places)].ways) && _refuse(
        "nobody leaves $(_symbol(role.by)), who would infect others for " *
            "good; add the reaction that ends it"
    )
    return _Infection{into, only(from), places}(
        symbols(r.rate, "the rate of `$r`")
    )
end

# The name of each operator and the places in a course that it counts entries
# into. With several groups, a name is what those of the groups share.
function _operators(courses)
    each = map(courses) do course
        found = [_name(s) for s in _stays(course)]
        return found, [Tuple(findall(==(n), found)) for n in unique(found)]
    end
    places = last(first(each))
    all(e -> last(e) == places, each) || _refuse(
        "the groups have different courses; give each the same steps"
    )
    names = map(places) do at
        return _shared_name([first(e)[first(at)] for e in each])
    end
    allunique(names) || _refuse(
        "the species of the groups need names that start the same and end in " *
            "the group, such as `E_child` and `E_adult`; got " *
            join(first(first(each)), ", ")
    )
    return Tuple(names), Tuple(places[2:end])
end
function _shared_name(names)
    allequal(names) && return first(names)
    words = string.(names)
    n = findfirst(k -> !allequal(first.(words, k)), 1:maximum(length, words))
    word = rstrip(first(first(words), n - 1), ['_'])
    isempty(word) && _refuse(
        "$(join(names, ", ")) are the same step in different groups, so " *
            "start their names the same, as in `E_child` and `E_adult`"
    )
    return Symbol(word)
end

end
