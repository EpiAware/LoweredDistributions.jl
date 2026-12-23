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
    exit, i.e. the minimum).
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

A composer whose branches are themselves `Parallel` or `Choose` cannot be folded
into a phase-type (those lower to a joint `CTMC` over several states, whose
vector or conditional meaning is not a scalar delay), so nesting one inside a
scalar composer raises a clear error rather than a silent misrepresentation.
"""
module LoweredDistributionsComposedDistributionsExt

using ComposedDistributions: Sequential, Parallel, Resolve, Compete, Choose,
    Shared, NoEvent, Uncertain, Varying, component_names, node_children
import ComposedDistributions: flat_dimension, reconstruct
import LoweredDistributions
import LoweredDistributions: lower
using LoweredDistributions: AbstractLowering, AbstractChainTrick, PhaseType,
    CTMC, PhaseTypeDist, state_index, _as_ctmc, _thinned, _split_noevent,
    _convolve_two, _exits, _padded, _with_absorbing, _flat, _unflatten, _start

# --- The phase-type of a lowered component ----------------------------------

# Every scalar composition works on phase types. A component is lowered first
# (a leaf through LoweredDistributions, a nested composer through the methods
# below) and then read as one.
_canonical(x) = _phasetype(lower(x))
function _canonical(d::Sequential)
    return _fold(_convolve_two, map(_canonical, d.components)...)
end

_phasetype(p::PhaseType) = p
_phasetype(c::AbstractChainTrick) = PhaseType(c)

# A CTMC folds into a phase-type only in the two-state Exponential fast path
# (one transient `on` phase to one absorbing state), the single CTMC that
# `LoweredDistributions.lower` produces from a leaf. A larger CTMC is a joint
# lowering from Parallel or Choose, whose vector or conditional meaning has no
# scalar phase-type form, so it stops here rather than being silently recast as
# the time to the joint absorbing state.
function _phasetype(m::CTMC)
    state_index(m, :noevent) === nothing || _throw_may_not_happen()
    n = length(m.states)
    n == 2 || throw(
        ArgumentError(
            "only the two-state Exponential CTMC folds into a phase-type; a " *
                "$(n)-state CTMC from Parallel or Choose has no scalar " *
                "phase-type form, so it cannot nest inside a scalar composition"
        )
    )
    return PhaseType(m)
end

# --- Deferred leaves: refused rather than lowered at their template ----------

@doc raw"""
    lower(d::Uncertain)

Refuse to lower a leaf whose parameters are distributions.

Lowering would use the template's parameter values and ignore the
distributions, which is the wrong model.
Collapse the leaf with `with_parameters` and lower the concrete delay instead.
"""
function lower(d::Uncertain)
    throw(
        ArgumentError(
            "cannot lower an Uncertain leaf: its parameters are " *
                "distributions, " *
                "and lowering would silently use the template values. " *
                "Collapse it " *
                "with `with_parameters` and lower the concrete delay."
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
    phases === nothing && return _canonical(d)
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
function lower(d::Sequential)
    parts = map(_sequence_part, d.components)
    pt = _fold(_convolve_two, map(first, parts)...)
    occurrence = _fold(_both, map(last, parts)...)
    occurrence === nothing && return pt
    return _thinned(_as_ctmc(pt), occurrence)
end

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
A step that may not happen sends that share to a `:noevent` state.
"""
function lower(d::Sequential, ::Type{CTMC})
    names = component_names(d)
    last_chain = _named_chain(d.components[end], names[end])
    length(d.components) == 1 && return last_chain
    steps = Base.front(d.components)
    parts = map(_sequence_part, steps)
    return _then(parts, Base.front(names), last_chain)
end

# A step as a chain with its states named after it. A race or split keeps its
# outcome names, a nested chain names its own steps, and a parallel or
# selector node keeps the joint states it names after its branches.
function _named_chain(
        c::Union{Sequential, Compete, Resolve, Parallel, Choose}, name::Symbol
    )
    return lower(c, CTMC)
end
_named_chain(c::Shared, name::Symbol) = _named_chain(c.dist, name)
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

# The steps before the last, each a phase type and the probability that it
# happens (`nothing` for always), run in turn and then into `final`. Whether
# each step happens is settled at the start, as for a thinned chain, so the
# share in which one does not starts in `:noevent`, added if `final` has none.
function _then(parts, names, final::CTMC)
    pts = map(first, parts)
    # The steps before the last run back to back: one phase type, whose
    # phases keep the steps' order.
    pt = _fold(_convolve_two, pts...)
    k = length(pt.α)
    # The index of `final`'s `:noevent` state, or zero when it has none.
    sink = something(state_index(final, :noevent), 0)
    entry, final_occurs = _entry(final, sink)
    occurs = prod(p -> something(p[2], 1), parts) * final_occurs
    thinned = sink > 0 || any(p -> !isnothing(p[2]), parts)
    needs_sink = sink == 0 && thinned
    m = length(final.states)
    n = k + m + needs_sink
    noevent = sink == 0 ? n : k + sink
    exits = _exits(pt.S)
    T = promote_type(
        Float64, eltype(pt.S), eltype(pt.α), typeof(occurs), eltype(final.Q),
        eltype(entry)
    )
    # Each array at its final size, element by element, as the block helpers
    # below are, so that every AD backend takes it.
    Q = T[
        if i <= k && j <= k
            pt.S[i, j]
        elseif i <= k
            j <= k + m ? exits[i] * entry[j - k] : zero(T)
        elseif i <= k + m && k < j <= k + m
            final.Q[i - k, j - k]
        else
            zero(T)
        end
            for i in 1:n, j in 1:n
    ]
    init = T[
        (i <= k ? occurs * pt.α[i] : zero(T)) +
            (thinned && i == noevent ? 1 - occurs : zero(T))
            for i in 1:n
    ]
    sizes = map(p -> length(p.α), pts)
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

# `name`, or `name_` when a state of `final` already has it. One check, not
# `_free_name`'s loop, which Enzyme's reverse mode cannot compile here.
_unused(name::Symbol, taken) = name in taken ? Symbol(name, :_) : name

# Where a chain enters `final`, given that its own event happens, and the
# probability that it does: the share starting in `:noevent` (state `sink`,
# or none when `sink` is zero) is set apart.
function _entry(final::CTMC, sink::Int)
    start = _start(final)
    occurs = sink == 0 ? one(eltype(start)) : 1 - start[sink]
    return [i == sink ? zero(x) : x / occurs for (i, x) in pairs(start)],
        occurs
end

# The same for a parallel or selector node, whose `lower` is already a CTMC.
lower(d::Union{Parallel, Choose}, ::Type{CTMC}) = lower(d)

# One step as its delay given that it happens, and the probability that it
# happens (`nothing` for a step that always does). A thinned step lowers to a
# chain with a `:noevent` sink; its delay is the chain without the sink.
function _sequence_part(c)
    l = lower(c)
    if l isa CTMC && state_index(l, :noevent) !== nothing
        return _split_noevent(l)
    end
    return _phasetype(l), nothing
end

_both(::Nothing, ::Nothing) = nothing
_both(a, ::Nothing) = a
_both(::Nothing, b) = b
_both(a, b) = a * b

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
"""
function lower(d::Compete, ::Type{CTMC})
    parts = map(_canonical, d.delays)
    joint = vec(collect(Iterators.product(map(p -> eachindex(p.α), parts)...)))
    pt = foldl((a, b) -> _race(b, a), parts)
    rates = map(p -> _exits(p.S), parts)
    exits = [rates[c][idx[c]] for idx in joint, c in eachindex(parts)]
    states = (
        [
            _free_name(Symbol("p", join(idx, "_")), component_names(d))
                for idx in joint
        ]...,
        component_names(d)...,
    )
    Q = _with_absorbing(pt.S, exits)
    return CTMC(states, Q, _padded(pt.α, length(parts)))
end

@doc raw"""
    lower(d::Resolve, ::Type{CTMC})

Lower a fixed-probability outcome node to a `CTMC` with one absorbing state per
outcome.

The chain starts in outcome `k`'s phases with probability `branch_probs[k]`,
and ends in the absorbing state named after that outcome.
A no-event outcome starts, and stays, in an absorbing state named `:noevent`,
as a thinned delay does.
"""
function lower(d::Resolve, ::Type{CTMC})
    names, delays, weights = _event_outcomes(d)
    parts = map(_canonical, delays)
    α, S = _mixture(weights, parts)
    # Nothing leaves for the `:noevent` state, which holds the weight left over.
    certain = length(names) == length(d.delays)
    outcomes = certain ? names : (names..., :noevent)
    k, n = length(α), length(outcomes)
    # The last phase of each outcome, and the outcome a phase belongs to.
    ends = cumsum(collect(map(p -> length(p.α), parts)))
    outcome(r) = searchsortedfirst(ends, r)
    rates = _exits(S)
    exits = [c == outcome(r) ? rates[r] : zero(rates[r]) for r in 1:k, c in 1:n]
    phases = map(1:k) do r
        c = outcome(r)
        first_phase = c == 1 ? 0 : ends[c - 1]
        return _free_name(Symbol(names[c], "_", r - first_phase), outcomes)
    end
    return CTMC(
        (phases..., outcomes...), _with_absorbing(S, exits),
        certain ? _padded(α, n) : _start_or_noevent(α, n)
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

# A phase name that no outcome has.
function _free_name(name::Symbol, taken::Tuple)
    while any(t -> t === name, taken)
        name = Symbol(name, "_")
    end
    return name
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
    _, delays, weights = _event_outcomes(d)
    α, S = _mixture(weights, map(_canonical, delays))
    length(delays) == length(d.delays) && return PhaseType(α, S)
    k = length(α)
    exits = [c == 1 ? r : zero(r) for r in _exits(S), c in 1:2]
    return CTMC(
        (ntuple(i -> Symbol("phase_", i), k)..., :absorbed, :noevent),
        _with_absorbing(S, exits), _start_or_noevent(α, 2)
    )
end

# The start weights and sub-generator of a mixture of phase types. The weights
# sum to less than one when a branch is not an event.
function _mixture(weights, parts)
    S = _blockdiag(map(p -> p.S, parts))
    starts = map(p -> p.α, parts)
    # Weight by weight: a tuple of two tracked types has no concrete `eltype`.
    T = promote_type(map(typeof, weights)..., map(eltype, starts)...)
    α = zeros(T, size(S, 1))
    offset = 0
    for (w, x) in zip(weights, starts)
        for i in eachindex(x)
            α[offset + i] = w * x[i]
        end
        offset += length(x)
    end
    return (α, S)
end

# --- Compete: competing-risks minimum ---------------------------------------

@doc raw"""
    lower(d::Compete)

Lower a racing-hazard one_of node to the competing-risks phase-type. The
generator is the Kronecker sum of the cause-specific lowerings, so absorption is
the first exit (the minimum of the racing delays).
"""
lower(d::Compete) = foldl(_race, map(_canonical, d.delays))

# Two phase types run side by side until either one exits.
function _race(p::PhaseType, q::PhaseType)
    return PhaseType(_product(p.α, q.α), _kron_sum(p.S, q.S))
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
"""
function lower(d::Parallel)
    return foldl(map(_branch, d.components, component_names(d))) do a, b
        states = _product(a.states, b.states, (x, y) -> Symbol(x, :__, y))
        CTMC(Tuple(states), _kron_sum(a.Q, b.Q), _product(a.init, b.init))
    end
end

# A branch as its chain, with the branch name on each state so the joint states
# stay unique.
function _branch(x, name::Symbol)
    m = _as_ctmc(_canonical(x))
    k = length(m.states) - 1
    states = (ntuple(j -> Symbol(name, :_, j), k)..., Symbol(name, :_absorbed))
    return CTMC(states, m.Q, m.init)
end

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
