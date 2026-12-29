@doc raw"""
    LoweredDistributionsComposedDistributionsExt

Lower a composed distribution to a backend-agnostic dynamical-systems
representation (a `LoweredDistributions.AbstractLowering`), so
`lower(compose(...))` yields a phase-type or continuous-time Markov chain for
the whole composed delay structure that a downstream Catalyst / ODE / Petri /
Jump backend can consume.

Hosted here rather than in ComposedDistributions itself: the Spec/generator
knowledge the composer methods of `lower` need is LoweredDistributions' domain,
so this extension reads ComposedDistributions' public composer types and reports back through `lower` rather than the other
way round. Composition of phase-types is closed under the algebra, so the
scalar composers lower exactly:

  - `lower(::Sequential)` convolves the step lowerings into one series phase-type
    (the steps run back to back, so phase `i`'s exit feeds phase `i + 1`).
  - `lower(::Resolve)` mixes the outcome lowerings into a hyper-phase-type
    weighted by the branch probabilities (cause and timing independent).
  - `lower(::Compete)` races the cause-specific lowerings through a
    competing-risks generator (the Kronecker sum, so absorption is the first
    exit, i.e. the minimum). A cause that is a chain races with its first step.
  - `lower(::Shared)` is transparent: a tie is a parameter-sharing annotation
    with no effect on the dynamics, so it lowers its wrapped leaf.

The two vector-valued composers have no single scalar time to absorption, so
they lower to a `CTMC` over a joint state space rather than a phase-type:

  - `lower(::Parallel)` runs the branches jointly and independently, so its
    generator is the Kronecker sum of the branch generators over the product
    state space.
  - `lower(::Choose)` activates exactly one alternative, chosen externally by
    the selector, so its generator is the block-diagonal union of the
    alternative generators.

A `Parallel` or `Choose` has several times and not one, so nothing can follow it
in a chain and it cannot be a cause in a race; both are errors.
It can be the last step of a chain, an outcome of a `Resolve`, or a branch of
another `Parallel`, each lowered to a `CTMC`.

A `branching` process lowers to the chain of one individual and the mean rate
at which it starts others.
"""
module LoweredDistributionsComposedDistributionsExt

using ComposedDistributions: AbstractOneOf, TruncatedTree, TruncatedBranching,
    Sequential, Parallel, Resolve, Compete, Choose,
    Shared, NoEvent, Uncertain, Varying, Branching, component_names,
    has_varying, node_children
import ComposedDistributions: flat_dimension, reconstruct
using Distributions: mean
import LoweredDistributions
import LoweredDistributions: lower, state_steps
using LoweredDistributions: AbstractLowering, AbstractChainTrick, PhaseType,
    CTMC, BranchingCTMC, PhaseTypeDist, primal, state_index, _as_ctmc,
    _transient_states,
    _in_series, _exits, _padded, _with_absorbing, _flat, _unflatten, _start

# --- A component as phases ----------------------------------------------------

# Every scalar composition works on the phases of its components: where each
# starts, and the rates `S` between its phases. When the event may not happen,
# the start weights sum to less than one, the rest being those who never start,
# and `fails` holds the rate at which each phase is left for good with no event.
# Otherwise `fails` is `nothing`. Whether an event may not happen is then known
# from the type, so a race or split of components infers.
struct _Part{A <: AbstractVector, M <: AbstractMatrix, F}
    start::A
    S::M
    fails::F
end
const _Happens = _Part{
    A, M, Nothing,
} where {A <: AbstractVector, M <: AbstractMatrix}
_part(x) = _lowered_part(lower(x))
_part(d::Shared) = _part(d.dist)
_lowered_part(l::PhaseType) = _Part(l.α, l.S, nothing)
_lowered_part(l::AbstractChainTrick) = _lowered_part(PhaseType(l))

# A chain with one transient and one absorbing state is an `Exponential`. A
# larger one may not happen, with a `:noevent` sink, or is the joint chain of a
# Parallel or Choose, which has no single time.
_lowered_part(l::CTMC{<:NTuple{2, Symbol}}) = _lowered_part(PhaseType(l))
function _lowered_part(m::CTMC)
    sink, phases = state_index(m, :noevent), _transient_states(m)
    sink !== nothing && length(m.states) == length(phases) + 2 ||
        _throw_several_times()
    return _Part(_start(m)[phases], m.Q[phases, phases], m.Q[phases, sink])
end
function _lowered_part(l)
    throw(
        ArgumentError(
            "the rates of a $(nameof(typeof(l))) change with the time since " *
                "its own start, so it cannot be one part of a larger chain"
        )
    )
end
@noinline function _throw_several_times()
    throw(
        ArgumentError(
            "a Parallel or Choose has a time for each branch, not one time, " *
                "so nothing can follow it in a chain and it cannot be a " *
                "cause in a race"
        )
    )
end

_may_fail(part::_Part) = part.fails !== nothing

# The rate at which each phase ends in the event.
_ends(part::_Happens) = _exits(part.S)
function _ends(part::_Part)
    left = _exits(part.S)
    return [left[i] - part.fails[i] for i in eachindex(left)]
end
# The share that never starts.
_never(start) = one(eltype(start)) - sum(start)

# A component as a lowering of its own, and as a phase type, which holds only
# an event that always happens.
_whole(part::_Happens) = _certain(part)
function _whole(part::_Part)
    k = length(part.start)
    ends = _ends(part)
    exits = [c == 1 ? ends[i] : part.fails[i] for i in 1:k, c in 1:2]
    # The number of phases is not known from the types, but that the chain has
    # more than two states is, and with it the type of its law.
    states = (ntuple(i -> Symbol(:phase_, i), k)..., :absorbed, :noevent)
    return CTMC(
        states::Tuple{Symbol, Symbol, Symbol, Vararg{Symbol}},
        _with_absorbing(part.S, exits), _start_or_noevent(part.start, 2)
    )
end
_certain(part::_Happens) = PhaseType(part.start, part.S)
_certain(part::_Part) = _throw_may_not_happen()

# --- Deferred leaves: refused rather than lowered at their template ----------

@doc raw"""
    lower(d::Uncertain)

Refuse to lower a leaf whose parameters are distributions.

Lowering would use the template's parameter values and ignore the
distributions, which is the wrong model.
Give the parameters values with `update(tree, params)` and lower the result.
"""
function lower(d::Uncertain)
    throw(
        ArgumentError(
            "cannot lower an Uncertain leaf: its parameters are " *
                "distributions, " *
                "and lowering would silently use the template values. " *
                "Give its parameters values with `update(tree, params)` " *
                "and lower the result."
        )
    )
end

@doc raw"""
    lower(d::Varying)

Refuse to lower a leaf that depends on a covariate context.

Instantiate the leaf at a context with `instantiate` and lower the result.
"""
function lower(d::Varying)
    throw(
        ArgumentError(
            "cannot lower a Varying leaf: it depends on a covariate context. " *
                "Instantiate it with `instantiate(d, context)` and lower " *
                "the result."
        )
    )
end

# A split whose chances depend on a covariate.
function lower(d::AbstractOneOf)
    throw(
        ArgumentError(
            "cannot lower a split whose chances depend on a covariate before " *
                "the covariate is known. Instantiate it with " *
                "`instantiate(tree; ...)` and lower the result."
        )
    )
end

@doc raw"""
    lower(d::Union{TruncatedTree, TruncatedBranching})

Refuse to lower a truncated tree.

Truncation is about which individuals have been seen by a given time, which is
no part of how an individual moves through the stages.
Lower the tree inside it.
"""
function lower(d::Union{TruncatedTree, TruncatedBranching})
    throw(
        ArgumentError(
            "cannot lower a truncated tree: truncation is about who has been " *
                "seen, which no chain of stages holds. Lower the tree " *
                "without it."
        )
    )
end

lower(d::Union{Uncertain, Varying}, ::Type{PhaseType}; kwargs...) = lower(d)

# A fixed phase count is a moment fit of the whole tree, which would read an
# uncertain or varying leaf's template values and drop the missing mass of a
# leaf that may never happen, so both are refused first.
_refuse_deferred(::NoEvent) = _throw_may_not_happen()
function _refuse_deferred(leaf)
    LoweredDistributions._is_defective(leaf) && _throw_may_not_happen()
    return nothing
end
@noinline function _throw_may_not_happen()
    throw(
        ArgumentError(
            "cannot lower a tree holding a leaf that may not happen to a " *
                "PhaseType: the event may never happen, which a proper phase " *
                "type cannot represent. Use `lower(tree, CTMC)`, which keeps " *
                "the missing probability in a `:noevent` sink."
        )
    )
end
_refuse_deferred(leaf::Union{Uncertain, Varying}) = lower(leaf)
function _refuse_deferred(
        d::Union{Sequential, Parallel, Resolve, Compete, Choose, Shared}
    )
    foreach(_refuse_deferred, node_children(d))
    return nothing
end

function lower(
        d::Union{Sequential, Resolve, Compete},
        ::Type{PhaseType}; phases::Union{Nothing, Int} = nothing, kwargs...
    )
    _refuse_deferred(d)
    phases === nothing && return _certain(_part(d))
    return invoke(
        lower, Tuple{Any, Type{PhaseType}}, d, PhaseType; phases, kwargs...
    )
end

function lower(d::Union{Parallel, Choose}, ::Type{PhaseType}; kwargs...)
    throw(
        ArgumentError(
            "a $(nameof(typeof(d))) has a time for each branch, not one " *
                "time, so it is not a phase type; lower one branch, or use " *
                "`lower(tree)` for the joint chain"
        )
    )
end

lower(d::Shared, ::Type{PhaseType}; kwargs...) =
    lower(d.dist, PhaseType; kwargs...)

# --- Sequential: series convolution -----------------------------------------

@doc raw"""
    lower(d::Sequential)

Lower a chain of steps to the series phase-type that convolves the step
lowerings. Phase `i`'s exit feeds the start of phase `i + 1`, so the absorbing
time is the sum of the step delays.
"""
lower(d::Sequential) = _whole(_part(d))
_part(d::Sequential) = _fold(_in_turn, map(_part, d.components)...)

# One component and then the next, which starts as the first one ends. Those for
# whom the second never starts leave the first with no event.
function _in_turn(a::_Part, b::_Part)
    ends = _ends(a)
    start, S = _in_series(a.start, a.S, ends, b.start, b.S)
    _may_fail(a) || _may_fail(b) || return _Part(start, S, nothing)
    k, never = length(ends), _may_fail(b) ? _never(b.start) : false
    fails = eltype(S)[
        i <= k ? ends[i] * never + _fails(a, i) : _fails(b, i - k)
            for i in eachindex(start)
    ]
    return _Part(start, S, fails)
end
_fails(part::_Happens, i) = false
_fails(part::_Part, i) = part.fails[i]

# A fold over a tuple whose entries differ in type, by recursion so it infers.
_fold(f, x) = x
_fold(f, x, y, rest...) = _fold(f, f(x, y), rest...)

@doc raw"""
    lower(d::Sequential, ::Type{CTMC})

Lower a chain of steps to a `CTMC` whose states are named after the steps.

Phase `j` of step `name` is the state `name_j`, so the time to an event is the
time to leave its step's phases.
The last step keeps its own outcomes: a chain that ends in a race or a split
ends in one absorbing state per outcome, named after it, as
`lower(outcome, CTMC)` gives.
A last step with one outcome ends in an absorbing state named after the step.
A step may not happen, as after `thin`.
Those for whom it does not go through the steps before it, and then to a `:noevent` state.
"""
function lower(d::Sequential, ::Type{CTMC})
    names = component_names(d)
    last_chain = _named_chain(d.components[end], names[end])
    length(d.components) == 1 && return last_chain
    steps = Base.front(d.components)
    parts = map(_part, steps)
    return _then(parts, Base.front(names), last_chain)
end

# A step as a chain with its states named after it. A race or split keeps its
# outcome names, a nested chain names its own steps, and a parallel or
# selector node keeps the joint states it names after its branches.
const _Node = Union{Sequential, Compete, Resolve, Parallel, Choose}
_named_chain(c::_Node, name::Symbol) = lower(c, CTMC)
_named_chain(c::Shared, name::Symbol) = _named_chain(c.dist, name)
_names_states(c) = c isa _Node
_names_states(c::Shared) = _names_states(c.dist)
function _named_chain(c, name::Symbol)
    m = _as_ctmc(lower(c))
    phase(s) = s !== :noevent && s !== :absorbed
    states = ntuple(length(m.states)) do i
        s = m.states[i]
        phase(s) || return s === :absorbed ? name : s
        return Symbol(name, :_, count(phase, m.states[1:i]))
    end
    return CTMC(states, m.Q, _start(m))
end

# The steps before the last, run in turn and then into `final`. Those for whom a
# step does not happen leave the step before it for `:noevent`, added if `final`
# has none.
function _then(parts, names, final::CTMC)
    # One component, whose phases keep the steps' order.
    before = _fold(_in_turn, parts...)
    k, m = length(before.start), length(final.states)
    # The index of `final`'s `:noevent` state, or zero when it has none.
    sink = something(state_index(final, :noevent), 0)
    needs_sink = sink == 0 && _may_fail(before)
    n = k + m + needs_sink
    noevent = sink == 0 ? n : k + sink
    ends, entry = _ends(before), _start(final)
    T = promote_type(
        Float64, eltype(before.S), eltype(before.start), eltype(final.Q),
        eltype(entry)
    )
    # Each array at its final size, element by element, as the block helpers
    # below are, so that every AD backend takes it.
    Q = T[
        if i <= k && j <= k
            before.S[i, j]
        elseif i <= k
            (j <= k + m ? ends[i] * entry[j - k] : zero(T)) +
                (_may_fail(before) && j == noevent ? _fails(before, i) : false)
        elseif i <= k + m && k < j <= k + m
            final.Q[i - k, j - k]
        else
            zero(T)
        end
            for i in 1:n, j in 1:n
    ]
    never = _may_fail(before) ? _never(before.start) : zero(T)
    init = T[
        if i <= k
            before.start[i]
        else
            _may_fail(before) && i == noevent ? never : zero(T)
        end
            for i in 1:n
    ]
    sizes = map(p -> length(p.start), parts)
    all_states = ntuple(n) do i
        i > k + m && return :noevent
        i > k && return final.states[i - k]
        return _phase_name(names, sizes, i, final.states)
    end
    return CTMC(all_states, Q, init)
end

# The name of phase `i` of the steps run back to back: phase `j` of step
# `name` is `name_j`, kept apart from the names in `taken`.
function _phase_name(names, sizes, i, taken)
    for (name, size) in zip(names, sizes)
        i <= size && return _unused(Symbol(name, :_, i), taken)
        i -= size
    end
    throw(BoundsError(sizes, i))
end

# `name`, or `name_` when it is taken. One check and not a loop, which Enzyme's
# reverse mode cannot compile inside a chain.
_unused(name::Symbol, taken) = name in taken ? Symbol(name, :_) : name

# The same for a parallel or selector node, whose `lower` is already a CTMC.
lower(d::Union{Parallel, Choose}, ::Type{CTMC}) = lower(d)

# --- Labelled outcomes: a CTMC with one absorbing state per cause -----------

# `lower(d)` merges every cause of a `Compete` or `Resolve` into one
# absorbing state, so which cause fired is lost. Lowering to a `CTMC` keeps
# one absorbing state per cause, named after it, so
# `absorption_probability(m, :cause)` reads the answer off by name.

@doc raw"""
    lower(d::Compete, ::Type{CTMC})

Lower a race between causes to a `CTMC` with one absorbing state per cause.

The transient states are the joint phases of all the causes, and the first
cause to exit decides which absorbing state the chain ends in.
Absorbing states are named after the causes.
A cause that is a chain races with its first step, and the phases of its other steps, `cause_1` and so on, follow when it wins.
A cause that may not happen can wait for good, and when every cause may, the
chance that all do is held in a `:noevent` state.
"""
function lower(d::Compete, ::Type{CTMC})
    parts, later = _first_and_later(d.delays)
    return _race_chain(_raced(parts), later, component_names(d))
end
# With no steps after the race, its joint phases lead to the causes.
function _race_chain(race, ::Tuple{Vararg{Nothing}}, names)
    n = length(race.joint)
    states = (
        ntuple(n) do i
            i == n && _all_can_wait(race) && return :noevent
            _joint_name(race.joint[i], names)
        end...,
        names...,
    )
    return CTMC(
        states, _with_absorbing(race.S, race.exits),
        _padded(race.start, length(names))
    )
end
_joint_name(phases, names) = _unused(Symbol("p", join(phases, "_")), names)

# The first step of each cause, and the steps after it as one part, `nothing`
# when it has none.
function _first_and_later(delays)
    steps = map(_flat_steps, delays)
    first_steps = map(s -> _part(first(s)), steps)
    return first_steps, map(s -> _later(Base.tail(s)), steps)
end
_flat_steps(d) = (d,)
_flat_steps(d::Sequential) = _flat_each(d.components...)
_flat_each() = ()
_flat_each(d, rest...) = (_flat_steps(d)..., _flat_each(rest...)...)
_later(::Tuple{}) = nothing
_later(steps::Tuple) = _fold(_in_turn, map(_part, steps)...)

# A race: its joint phases as the phase of each cause, where they start, the
# rates between them and those at which each cause wins.
function _raced(parts)
    causes = map(_waiting, parts)
    # This refuses a race of too many stages, so it comes first.
    start, S = foldl(_race, causes)
    phases = map(c -> [(i,) for i in eachindex(c[1])], causes)
    joint = foldl((a, b) -> _product(a, b, (x, y) -> (x..., y...)), phases)
    rates = map(_ends, parts)
    # In its last phase a cause that does not happen waits for good.
    ends(c, i) = i > length(rates[c]) ? zero(eltype(rates[c])) : rates[c][i]
    exits = [ends(c, idx[c]) for idx in joint, c in eachindex(causes)]
    return (; parts, joint, start, S, exits)
end
# When every cause may fail, the last phase is where all wait for good. It is
# read from the types of the parts, so that the type of the result is known.
_all_can_wait(race) = all(_may_fail, race.parts)

# A race whose winner can have steps left: the joint phases, and then the phases
# of the steps after each cause that has any, entered when that cause wins.
function _and_later(race, later)
    owners, steps = _with_steps(later)
    waits = _all_can_wait(race)
    k = length(race.start) - waits
    owner = reduce(
        vcat, map((c, p) -> fill(c, length(p.start)), owners, steps)
    )
    enter = mapreduce(p -> p.start, vcat, steps)
    R = _blockdiag(map(p -> p.S, steps))
    n = k + length(owner)
    T = promote_type(
        eltype(race.start), eltype(race.S), eltype(race.exits), eltype(enter),
        eltype(R)
    )
    S = T[
        if i <= k
            j <= k ? race.S[i, j] : race.exits[i, owner[j - k]] * enter[j - k]
        else
            j <= k ? zero(T) : R[i - k, j - k]
        end
            for i in 1:n, j in 1:n
    ]
    start = _padded(race.start[1:k], length(owner))
    waits || any(_may_fail, steps) ||
        return _Part(start, S, nothing), owner, k
    # Those for whom the steps after a cause never start leave as it wins.
    never = map(p -> _never(p.start), steps)
    stops = mapreduce(vcat, steps) do p
        return T[_fails(p, i) for i in eachindex(p.start)]
    end
    fails = T[
        if i > k
            stops[i - k]
        else
            (waits ? race.S[i, k + 1] : zero(T)) +
                sum(map((c, x) -> race.exits[i, c] * x, owners, never))
        end
            for i in 1:n
    ]
    return _Part(start, S, fails), owner, k
end
# The causes with steps after the first, by number, and those steps.
_with_steps(later) = _steps_from(1, later...)
_steps_from(c) = (), ()
function _steps_from(c, p, rest...)
    owners, steps = _steps_from(c + 1, rest...)
    return p === nothing ? (owners, steps) : ((c, owners...), (p, steps...))
end

function _race_chain(race, later, names)
    part, owner, k = _and_later(race, later)
    ends = _ends(part)
    n, m = length(part.start), length(names)
    direct = map(isnothing, later)
    outcomes = _may_fail(part) ? (names..., :noevent) : names
    exits = [
        if c > m
            _fails(part, i) * one(ends[i])
        elseif i <= k
            direct[c] ? race.exits[i, c] : zero(ends[i])
        else
            owner[i - k] == c ? ends[i] : zero(ends[i])
        end
            for i in 1:n, c in eachindex(outcomes)
    ]
    states = ntuple(n) do i
        i <= k && return _joint_name(race.joint[i], names)
        c = owner[i - k]
        stage = count(==(c), @view owner[1:(i - k)])
        return _unused(Symbol(names[c], "_", stage), outcomes)
    end
    return CTMC(
        (states..., outcomes...), _with_absorbing(part.S, exits),
        _may_fail(part) ? _start_or_noevent(part.start, length(outcomes)) :
            _padded(part.start, m)
    )
end

# A cause of a race as start weights and rates. One that may not happen has a
# last phase that nothing leaves, where it waits for good.
_waiting(part::_Happens) = part.start, part.S
function _waiting(part::_Part)
    k = length(part.start)
    T = promote_type(eltype(part.start), eltype(part.S), Float64)
    start = T[i <= k ? part.start[i] : _never(part.start) for i in 1:(k + 1)]
    S = T[
        if i > k
            zero(T)
        else
            j <= k ? part.S[i, j] : part.fails[i]
        end
            for i in 1:(k + 1), j in 1:(k + 1)
    ]
    return start, S
end

@doc raw"""
    lower(d::Resolve, ::Type{CTMC})

Lower a fixed-probability outcome node to a `CTMC` with one absorbing state per
outcome.

The chain starts in outcome `k`'s phases with probability `branch_probs[k]`,
and ends in the absorbing state named after that outcome.
A no-event outcome starts, and stays, in an absorbing state named `:noevent`,
as a thinned delay does.
With an outcome that is a parallel or selector node, each outcome keeps its own
states as a branch of `lower(parallel(...))` does.
"""
function lower(d::Resolve, ::Type{CTMC})
    names, delays, weights = _event_outcomes(d)
    any(_is_joint, delays) && return _split_of_chains(d, names, delays, weights)
    parts = map(_part, delays)
    split = _split(d, weights, parts)
    outcomes = _may_fail(split) ? (names..., :noevent) : names
    k, n = length(split.start), length(outcomes)
    # The last phase of each outcome, and the outcome a phase belongs to.
    last_phases = cumsum(collect(map(p -> length(p.start), parts)))
    outcome(r) = searchsortedfirst(last_phases, r)
    ends = _ends(split)
    exits = [
        if c == outcome(r)
            ends[r]
        else
            c > length(names) ? _fails(split, r) * one(ends[r]) : zero(ends[r])
        end
            for r in 1:k, c in 1:n
    ]
    phases = map(1:k) do r
        c = outcome(r)
        first_phase = c == 1 ? 0 : last_phases[c - 1]
        return _unused(Symbol(names[c], "_", r - first_phase), outcomes)
    end
    return CTMC(
        (phases..., outcomes...), _with_absorbing(split.S, exits),
        _may_fail(split) ? _start_or_noevent(split.start, n) :
            _padded(split.start, n)
    )
end

# A node with a time for each branch, which lowers to a joint chain.
_is_joint(d) = d isa Union{Parallel, Choose}
_is_joint(d::Shared) = _is_joint(d.dist)

# A split with an outcome that has several times of its own: the outcomes'
# chains side by side, each started with its probability. The states of each
# are named after the outcome, and those of a joint chain keep its names too.
function _split_of_chains(d, names, delays, weights)
    chains = map(_branch, delays, names)
    n = sum(m -> length(m.states), chains)
    states = (mapreduce(m -> collect(m.states), vcat, chains)...,)
    Q = _blockdiag(map(m -> m.Q, chains))
    starts = mapreduce((m, w) -> w .* m.init, vcat, chains, weights)
    length(names) == length(d.delays) && return CTMC(states, Q, starts)
    return CTMC(
        (states..., :noevent), _with_absorbing(Q, zeros(n, 1)),
        _start_or_noevent(starts, 1)
    )
end

# Start weights `α` followed by `n` absorbing states, the last of which is
# `:noevent` and takes what `α` leaves.
function _start_or_noevent(α, n)
    init = _padded(α, n)
    rest = one(eltype(init)) - sum(α)
    init[end] = max(rest, zero(rest))
    return init
end

# The outcomes that are events: their names, delays and probabilities.
function _event_outcomes(d::Resolve)
    names, delays, weights = _event_outcomes(
        component_names(d), Tuple(d.delays), Tuple(d.branch_probs)
    )
    isempty(names) && throw(
        ArgumentError(
            "no outcome of this Resolve is an event, so there is " *
                "no delay to lower"
        )
    )
    return names, delays, weights
end
_event_outcomes(::Tuple{}, ::Tuple{}, ::Tuple{}) = (), (), ()
function _event_outcomes(names::Tuple, delays::Tuple, weights::Tuple)
    ns, ds, ws = _event_outcomes(map(Base.tail, (names, delays, weights))...)
    first(delays) isa NoEvent && return ns, ds, ws
    return (first(names), ns...), (first(delays), ds...),
        (first(weights), ws...)
end

# --- Resolve: hyper-phase-type mixture --------------------------------------

@doc raw"""
    lower(d::Resolve)

Lower a fixed-probability one_of node to the hyper-phase-type that mixes the
outcome lowerings, weighting each outcome's initial distribution by its branch
probability.

With a no-event branch the result is a `CTMC` with a `:noevent` state, as for a
thinned delay.
"""
function lower(d::Resolve)
    any(_is_joint, d.delays) && return lower(d, CTMC)
    return _whole(_part(d))
end
function _part(d::Resolve)
    any(_is_joint, d.delays) && _throw_several_times()
    _, delays, weights = _event_outcomes(d)
    return _split(d, weights, map(_part, delays))
end

# The outcomes of `d` that are events, side by side, each started with its
# probability. The weights sum to less than one when some outcome is no event.
function _split(d::Resolve, weights, parts)
    starts, S = map(p -> p.start, parts), _blockdiag(map(p -> p.S, parts))
    # Weight by weight: a tuple of two tracked types has no concrete `eltype`.
    T = promote_type(map(typeof, weights)..., map(eltype, starts)...)
    start = zeros(T, size(S, 1))
    offset = 0
    for (w, x) in zip(weights, starts)
        for i in eachindex(x)
            start[offset + i] = w * x[i]
        end
        offset += length(x)
    end
    length(parts) == length(d.delays) && !any(_may_fail, parts) &&
        return _Part(start, S, nothing)
    fails = mapreduce(vcat, parts) do part
        return eltype(S)[_fails(part, i) for i in eachindex(part.start)]
    end
    return _Part(start, S, fails)
end

# --- Compete: competing-risks minimum ---------------------------------------

@doc raw"""
    lower(d::Compete)

Lower a racing-hazard one_of node to the competing-risks phase-type. The
generator is the Kronecker sum of the cause-specific lowerings, so absorption is
the first exit (the minimum of the racing delays).
A cause that is a chain races with its first step, and its other steps follow when it wins.
For a race between whole chains, make each cause one delay with `convolved`.
"""
lower(d::Compete) = _whole(_part(d))
function _part(d::Compete)
    parts, later = _first_and_later(d.delays)
    all(isnothing, later) || return first(_and_later(_raced(parts), later))
    α, S = foldl(_race, map(_waiting, parts))
    all(_may_fail, parts) || return _Part(α, S, nothing)
    # In the last phase every cause waits for good, so that is no event.
    k = length(α) - 1
    return _Part(α[1:k], S[1:k, 1:k], S[1:k, k + 1])
end

# Two causes run side by side until either one exits.
function _race((α, S), (β, R))
    _check_pairs(length(α), length(β))
    return _product(α, β), _kron_sum(S, R)
end

# Delays that run side by side need a stage for every pair of theirs. This many
# take 200 MB.
const _MAX_PAIRS = 5_000
function _check_pairs(m, n)
    m * n <= _MAX_PAIRS || throw(
        ArgumentError(
            "delays that run side by side, as in a race or a parallel tree, " *
                "need a stage for every pair of theirs, here $m times $n, " *
                "above the limit of $_MAX_PAIRS. Narrow delays need many, " *
                "so use wider ones or, when a spread is being fitted, keep " *
                "it away from zero"
        )
    )
    return nothing
end

# --- Shared: transparent tie ------------------------------------------------

@doc raw"""
    lower(d::Shared)

Lower a shared-parameter leaf by lowering its wrapped distribution. The tie is a
parameter-sharing annotation with no effect on the dynamics.
"""
lower(d::Shared) = lower(d.dist)

# --- Parallel: independent joint CTMC ---------------------------------------

@doc raw"""
    lower(d::Parallel)

Lower independent branches to the joint continuous-time Markov chain whose
generator is the Kronecker sum of the branch generators over the product state
space. The branches evolve independently, each reaching its own absorbing state.
The chain starts from the product of the branches' initial distributions.

A joint state is a state of each branch, joined by `__`.
A branch of one delay has the states `name_1`, `name_2` and so on, and is over
in `name`.
Any other branch has the states of `lower(branch, CTMC)`, each after the
branch's name, so its outcomes stay apart.

# Examples

```jldoctest
using LoweredDistributions, ComposedDistributions, Distributions

tree = parallel(
    :path => resolve(
        :death => (Exponential(4.0), 0.2), :discharge => Exponential(9.0)
    ),
    :report => Exponential(1.0)
)
lower(tree).states[end - 1:end]

# output

(:path_discharge__report_1, :path_discharge__report)
```
"""
function lower(d::Parallel)
    return foldl(map(_branch, d.components, component_names(d))) do a, b
        _check_pairs(length(a.states), length(b.states))
        states = _product(a.states, b.states, (x, y) -> Symbol(x, :__, y))
        CTMC(Tuple(states), _kron_sum(a.Q, b.Q), _product(a.init, b.init))
    end
end

# A branch as its chain, with the branch name on each state so the joint states
# stay unique. A single delay is over in the state `name`.
function _branch(x, name::Symbol)
    m = _named_chain(x, name)
    _names_states(x) && return _renamed(m, s -> Symbol(name, :_, s))
    return _renamed(m, s -> s === :noevent ? Symbol(name, :_, s) : s)
end
_renamed(m::CTMC, f) = CTMC(map(f, m.states), m.Q, _start(m))

# --- Choose: selector-switched block-diagonal CTMC --------------------------

@doc raw"""
    lower(d::Choose)

Lower a selector switch to the block-diagonal continuous-time Markov chain that
unions the alternative generators. Exactly one alternative is active, chosen
externally by the selector, so the alternatives share no transitions.
The chain starts in the first alternative.
To start in another, lower that alternative on its own.
"""
function lower(d::Choose)
    branches = map(_branch, d.alternatives, component_names(d))
    states = Tuple(mapreduce(b -> collect(b.states), vcat, branches))
    start = first(branches).init
    return CTMC(
        states, _blockdiag(map(b -> b.Q, branches)),
        _padded(start, length(states) - length(start))
    )
end

# --- Which steps each state is in -------------------------------------------

state_steps(d::Union{_Node, Shared}) = _steps(d, ())

# The steps that each state of `d` before the end is in, in the order that
# `lower` puts the states. `path` holds the steps that `d` is itself in.
_steps(d, path) = _Steps[path for _ in 1:length(_part(d).start)]
const _Steps = Tuple{Vararg{Symbol}}
_steps(d::Shared, path) = _steps(d.dist, path)
_steps(d::Union{Sequential, Choose}, path) =
    _steps_in_turn(component_names(d), node_children(d), path)
function _steps(d::Resolve, path)
    names, delays, _ = _event_outcomes(d)
    return _steps_in_turn(names, delays, path)
end
_steps_in_turn(names, parts, path) = mapreduce(
    (part, name) -> _steps(part, (path..., name)), vcat, parts, names
)
# Every cause of a race waits, but one that may not happen can also wait for
# good, which is its last state and in no step. The steps after the first of a
# cause come after the race.
function _steps(d::Compete, path)
    causes = map(d.delays, component_names(d)) do cause, name
        return _step_paths(cause, (name,))
    end
    parts = map(steps -> _part(first(first(steps))), causes)
    waits = map(causes, parts) do steps, part
        named = _steps(first(steps)...)
        return _may_fail(part) ? _Steps[named..., ()] : named
    end
    joint = foldl(_side_by_side, waits)
    all(_may_fail, parts) && pop!(joint)
    later = mapreduce(vcat, causes) do steps
        rest = map(s -> _steps(s...), Base.tail(steps))
        return reduce(vcat, rest; init = _Steps[])
    end
    return _Steps[(path..., steps...) for steps in vcat(joint, later)]
end
# The steps of a cause, each with its place in the tree.
_step_paths(d, path) = ((d, path),)
_step_paths(d::Sequential, path) = _paths_each(
    path, d.components, component_names(d)
)
_paths_each(path, ::Tuple{}, ::Tuple{}) = ()
_paths_each(path, parts, names) = (
    _step_paths(first(parts), (path..., first(names)))...,
    _paths_each(path, Base.tail(parts), Base.tail(names))...,
)
_side_by_side(a, b) = _product(a, b, (x, y) -> (x..., y...))
# A branch that is over is in no step, and `nothing` stands for that until the
# states in which every branch is over are left out.
function _steps(d::Parallel, path)
    branches = map(d.components, component_names(d)) do branch, name
        chain = _branch(branch, name)
        steps = Union{Nothing, _Steps}[nothing for _ in chain.states]
        steps[_transient_states(chain)] = _steps(branch, (name,))
        return steps
    end
    joint = foldl(branches) do a, b
        return _product(a, b, _still_going)
    end
    return _Steps[(path..., steps...) for steps in joint if steps !== nothing]
end
_still_going(::Nothing, ::Nothing) = nothing
_still_going(a, b) = (something(a, ())..., something(b, ())...)

# --- Branching: individuals who start others --------------------------------

@doc raw"""
    lower(b::Branching)

Lower a branching process to the ODE of its expected number of individuals and
events over time, which `ode_problem` builds.

Each delay must lower to a chain of stages.
A state of the result holds an expected number:

  - `birth` counts the births so far, without the ancestors, and any other
    outcome of the child is counted under its own name;
  - `child_<phase>` holds the potential children still to be resolved, and
    `child_noevent` those that never will be;
  - the course has the states that `lower(course, CTMC)` names, or
    `course_<j>` and `course` when it is a single delay;
  - `seeds` counts the ancestors, when they arrive with a gap law.

Otherwise the ancestors are there at time 0, one of them or as many as
`seeds` has zeros.
Ancestors at later times are an error, as is a child or a course that reads its
parent's course, since the rate of a birth then depends on more than the
stage an individual is in.

# Examples

```julia
using LoweredDistributions, ComposedDistributions, Distributions
using OrdinaryDiffEqTsit5
using LoweredDistributions: ode_problem, state_index

b = branching(
    Poisson(2.0), Gamma(2.0, 2.0),
    compete(:birth => Exponential(4.0), :blocked => Exponential(8.0))
)
m = lower(b)
sol = solve(ode_problem(m, (0.0, 30.0)), Tsit5())
sol(30.0)[state_index(m, :birth)]
```
"""
function lower(b::Branching)
    _check_no_parent(b.child)
    _check_no_parent(b.course)
    child = _child_block(b.child)
    course = _course_block(b.course)
    gap = _gap_block(b.seeds)
    states = (child.states..., course.states..., gap.states...)
    Q = _blockdiag((child.Q, course.Q, gap.Q))

    # What each birth starts, and what each ancestor does.
    potential = mean(b.offspring) .* child.start
    none = zeros(length(gap.start))
    born = vcat(potential, course.start, none)
    next_gap = vcat(zero(potential), zero(course.start), gap.start)
    # The rates into the counts of births and of ancestors.
    k = length(child.states) + length(course.states)
    births = _rates_into(Q, findfirst(==(:birth), child.states))
    arrivals = isempty(gap.states) ? zero(births) :
        _rates_into(Q, k + findfirst(==(:seeds), gap.states))
    B = [
        births[i] * born[j] + arrivals[i] * (born[j] + next_gap[j])
            for i in eachindex(states), j in eachindex(states)
    ]
    start = _at_time_zero(b.seeds) .* born .+ next_gap
    return BranchingCTMC(CTMC(states, Q, nothing), B, start)
end
_rates_into(Q, j) = [i == j ? zero(Q[i, j]) : Q[i, j] for i in axes(Q, 1)]

function _check_no_parent(d)
    d === nothing || !has_varying(d) || throw(
        ArgumentError(
            "the child or the course reads its parent's course, so the rate " *
                "of a birth depends on more than the stage an individual is " *
                "in. For a child blocked at an event of its parent, lower " *
                "the race with that event's delay instead, such as " *
                "`compete(:birth => delay, :blocked => isolation_delay)`, " *
                "which has the same expected births"
        )
    )
    return nothing
end

# A chain as its states, generator and start.
_block(m::CTMC) = (; m.states, m.Q, start = _start(m))
_no_block() = (states = (), Q = zeros(0, 0), start = zeros(0))

# The phases of a child, and its share that never happens, are named after it,
# so that they stay apart from those of the course.
function _child_block(c)
    m = _named_chain(c, :birth)
    state_index(m, :birth) === nothing && throw(
        ArgumentError(
            "a branching child needs a `:birth` outcome; got $(m.states)"
        )
    )
    states = ntuple(length(m.states)) do i
        s = m.states[i]
        ends = iszero(primal(m.Q[i, i])) && s !== :noevent
        return ends ? s : Symbol(:child_, s)
    end
    return (; states, m.Q, start = _start(m))
end
_course_block(::Nothing) = _no_block()
_course_block(c) = _block(_named_chain(c, :course))

# How ancestors arrive: together at time 0, or with a chain for the gap between
# them, which starts again at each arrival.
_gap_block(::Nothing) = _no_block()
_gap_block(gap) = _block(_named_chain(gap, :seeds))
function _gap_block(times::AbstractVector)
    all(iszero, times) || throw(
        ArgumentError(
            "an ODE starts at time 0, so ancestors at later times cannot be " *
                "part of it; got seeds at $times. Give a gap law, or add the " *
                "solutions started at each time"
        )
    )
    return _no_block()
end
_at_time_zero(::Nothing) = 1
_at_time_zero(times::AbstractVector) = length(times)
_at_time_zero(gap) = 0

# --- Block matrices ---------------------------------------------------------

# Each array is made at its final size, element by element. ReverseDiff cannot
# take `kron` or a broadcast that mixes tracked and plain numbers, and Enzyme
# crashes on a comprehension that grows its array (`for x in a for y in b`).

# The generator of two chains that move independently.
function _kron_sum(A, B)
    T = promote_type(eltype(A), eltype(B))
    states = _product(axes(A, 1), axes(B, 1), tuple)
    return T[
        (j == l ? A[i, k] : zero(T)) + (i == k ? B[j, l] : zero(T))
            for (i, j) in states, (k, l) in states
    ]
end

# `f` of every pair from `a` and `b`, the second moving fastest.
_product(a, b, f = *) = vec([f(x, y) for y in b, x in a])

function _blockdiag(mats)
    T = mapreduce(eltype, promote_type, mats)
    total = sum(m -> size(m, 1), mats)
    out = zeros(T, total, total)
    offset = 0
    for m in mats
        block = offset .+ axes(m, 1)
        for (j, l) in pairs(block), (i, k) in pairs(block)
            out[k, l] = m[i, j]
        end
        offset += size(m, 1)
    end
    return out
end

# --- The flat parameter vector of a lowered object --------------------------

# A lowered object is fittable through the same two functions as a composed
# tree: `flat_dimension` is the length of its flat parameter vector and
# `reconstruct` rebuilds it from one.
# The flat order is the rates for an `ErlangChain`, a `Coxian` and a `CTMC`,
# `[α; vec(S)]` for a `PhaseType`, `[rates; multipliers]` for a
# `PiecewiseCTMC`, and that of the phase type for a `PhaseTypeDist`.
const _Flat = Union{AbstractLowering, PhaseTypeDist}

flat_dimension(l::_Flat) = length(_flat(l))

reconstruct(l::_Flat, x::AbstractVector) = _unflatten(l, x)

end # module LoweredDistributionsComposedDistributionsExt
