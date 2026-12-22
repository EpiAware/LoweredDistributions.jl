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
    _flat, _unflatten

# --- Canonical (α, S) view of a lowered component ---------------------------

# Every scalar composition works on the canonical phase-type pair (α, S): an
# initial distribution over transient phases and a sub-generator. A component
# is lowered first (a leaf through LoweredDistributions, a nested composer
# through the methods below) and then canonicalised.
_canonical(x) = _pair(_phasetype(lower(x)))
_canonical(d::Sequential) = _fold(_series, map(_canonical, d.components)...)

# Element type every composition assembles in: the widest of the parts,
# floated. An AD dual promotes with `Float64` to itself, so a differentiated
# rate carries through the assembly.
_promoted(Ts::Type...) = promote_type(Ts..., Float64)
_eltypes(xs...) = _promoted(map(eltype, xs)...)

# The element type of an already-canonicalised `(α, S)` pair.
_pair_eltype((α, S)) = _eltypes(α, S)

_phasetype(p::PhaseType) = p
_phasetype(c::AbstractChainTrick) = PhaseType(c)

# A CTMC folds into a phase-type only in the two-state Exponential fast path
# (one transient `on` phase to one absorbing state), the single CTMC that
# `LoweredDistributions.lower` produces from a leaf. A larger CTMC is a joint
# lowering from Parallel or Choose, whose vector or conditional meaning has no
# scalar phase-type form, so it stops here rather than being silently recast as
# the time to the joint absorbing state.
function _phasetype(m::CTMC)
    n = length(m.states)
    n == 2 || throw(
        ArgumentError(
            "only the two-state Exponential CTMC folds into a phase-type; a " *
                "$(n)-state CTMC from Parallel or Choose has no scalar " *
                "phase-type form, so it cannot nest inside a scalar composition"
        )
    )
    q = m.Q[1, 1]
    T = _promoted(typeof(q))
    return PhaseType([one(T)], fill(convert(T, q), 1, 1))
end

function _pair(p::PhaseType)
    T = _eltypes(p.α, p.S)
    return (Vector{T}(p.α), Matrix{T}(p.S))
end

# The per-phase exit rate to absorption is the row shortfall of the
# sub-generator.
_exit(S) = [-sum(@view S[i, :]) for i in axes(S, 1)]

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
function _refuse_deferred(leaf)
    LoweredDistributions._is_defective(leaf) && throw(
        ArgumentError(
            "cannot lower a tree holding a defective (thinned) leaf to a " *
                "PhaseType: the event may never happen, which a proper phase " *
                "type cannot represent. Use `lower(tree, CTMC)`, which keeps " *
                "the missing probability in a `:noevent` sink."
        )
    )
    return nothing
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
    phases === nothing && return PhaseType(_canonical(d)...)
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
    pt = PhaseType(_fold(_series, map(first, parts)...)...)
    occurrence = _fold(_both, map(last, parts)...)
    occurrence === nothing && return pt
    return _thinned(_as_ctmc(pt), occurrence)
end

# A fold over a tuple whose entries differ in type, by recursion so it infers.
_fold(f, x) = x
_fold(f, x, y, rest...) = _fold(f, f(x, y), rest...)

# The same chain as a `CTMC`: with an absorbing state for the event, and a
# `:noevent` sink when a step is thinned.
lower(d::Sequential, ::Type{CTMC}) = _as_ctmc(lower(d))

# One step as its delay given that it happens, and the probability that it
# happens (`nothing` for a step that always does). A thinned step lowers to a
# chain with a `:noevent` sink; its delay is the chain without the sink.
function _sequence_part(c)
    l = lower(c)
    if l isa CTMC && state_index(l, :noevent) !== nothing
        pt, p = _split_noevent(l)
        return _pair(pt), p
    end
    return _pair(_phasetype(l)), nothing
end

_both(::Nothing, ::Nothing) = nothing
_both(a, ::Nothing) = a
_both(::Nothing, b) = b
_both(a, b) = a * b

function _series((αa, Sa), (αb, Sb))
    ka, kb = length(αa), length(αb)
    T = _eltypes(αa, Sa, αb, Sb)
    sa = _exit(Sa)
    α = vcat(Vector{T}(αa), zeros(T, kb))
    S = zeros(T, ka + kb, ka + kb)
    S[1:ka, 1:ka] .= Sa
    # a's exit feeds the start of b (the outer product of the exit rates and
    # αb).
    S[1:ka, (ka + 1):end] .= sa .* reshape(αb, 1, kb)
    S[(ka + 1):end, (ka + 1):end] .= Sb
    return (α, S)
end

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
    names = collect(component_names(d))
    pairs = map(_canonical, d.delays)
    ks = map(p -> length(first(p)), pairs)
    m = length(pairs)
    T = _promoted(map(_pair_eltype, pairs)...)
    joint = vec(collect(Iterators.product(map(k -> 1:k, ks)...)))
    row = Dict(idx => r for (r, idx) in enumerate(joint))
    nt = length(joint)
    n = nt + m
    Q = zeros(T, n, n)
    init = zeros(T, n)
    for (r, idx) in enumerate(joint)
        init[r] = prod(pairs[c][1][idx[c]] for c in 1:m)
        for c in 1:m
            S = pairs[c][2]
            i = idx[c]
            for jp in 1:ks[c]
                jp == i && continue
                S[i, jp] > 0 || continue
                moved = Base.setindex(idx, jp, c)
                Q[r, row[moved]] += S[i, jp]
            end
            Q[r, nt + c] += _exit(S)[i]
        end
        Q[r, r] = -sum(Q[r, :])
    end
    states = (
        [Symbol("p", join(idx, "_")) for idx in joint]...,
        Symbol.(names)...,
    )
    return CTMC(states, Q, init)
end

@doc raw"""
    lower(d::Resolve, ::Type{CTMC})

Lower a fixed-probability outcome node to a `CTMC` with one absorbing state per
outcome.

The chain starts in outcome `k`'s phases with probability `branch_probs[k]`,
and ends in the absorbing state named after that outcome.
A no-event outcome starts, and stays, in its absorbing state.
"""
function lower(d::Resolve, ::Type{CTMC})
    names = collect(component_names(d))
    weights = collect(float.(d.branch_probs))
    pairs = [x isa NoEvent ? nothing : _canonical(x) for x in d.delays]
    m = length(pairs)
    pair_types = map(p -> p === nothing ? Float64 : _pair_eltype(p), pairs)
    T = _promoted(typeof(first(weights)), pair_types...)
    ks = [p === nothing ? 0 : length(first(p)) for p in pairs]
    offsets = cumsum([0; ks])
    nt = last(offsets)
    n = nt + m
    Q = zeros(T, n, n)
    init = zeros(T, n)
    for c in 1:m
        if pairs[c] === nothing
            init[nt + c] = weights[c]
            continue
        end
        α, S = pairs[c]
        ex = _exit(S)
        for i in 1:ks[c]
            r = offsets[c] + i
            init[r] = weights[c] * α[i]
            for jp in 1:ks[c]
                jp == i && continue
                S[i, jp] > 0 && (Q[r, offsets[c] + jp] += S[i, jp])
            end
            Q[r, nt + c] += ex[i]
            Q[r, r] = -sum(Q[r, :])
        end
    end
    states = (
        [Symbol(names[c], "_", i) for c in 1:m for i in 1:ks[c]]...,
        Symbol.(names)...,
    )
    return CTMC(states, Q, init)
end

# --- Resolve: hyper-phase-type mixture --------------------------------------

@doc raw"""
    lower(d::Resolve)

Lower a fixed-probability one_of node to the hyper-phase-type that mixes the
outcome lowerings, weighting each outcome's initial distribution by its branch
probability.
"""
function lower(d::Resolve)
    any(x -> x isa NoEvent, d.delays) && throw(
        ArgumentError(
            "a Resolve with a no-event branch is defective (it places " *
                "mass at no event) and has no phase-type lowering; its " *
                "initial distribution cannot sum to one"
        )
    )
    weights = collect(float.(d.branch_probs))
    pairs = map(_canonical, d.delays)
    return PhaseType(_mixture(weights, pairs)...)
end

function _mixture(weights, pairs)
    T = reduce(
        promote_type, map(_pair_eltype, pairs);
        init = _eltypes(weights)
    )
    α = T[]
    for (w, (αi, _)) in zip(weights, pairs)
        append!(α, w .* αi)
    end
    return (α, _blockdiag(T, [S for (_, S) in pairs]))
end

# --- Compete: competing-risks minimum ---------------------------------------

@doc raw"""
    lower(d::Compete)

Lower a racing-hazard one_of node to the competing-risks phase-type. The
generator is the Kronecker sum of the cause-specific lowerings, so absorption is
the first exit (the minimum of the racing delays).
"""
function lower(d::Compete)
    pair = _canonical(first(d.delays))
    for c in Base.tail(d.delays)
        pair = _min(pair, _canonical(c))
    end
    return PhaseType(pair...)
end

function _min((αa, Sa), (αb, Sb))
    ka, kb = length(αa), length(αb)
    T = _eltypes(αa, Sa, αb, Sb)
    α = Vector{T}(_kron(αa, αb))
    S = zeros(T, ka * kb, ka * kb)
    # (i, j) -> row (i - 1) * kb + j; exit when either sub-chain exits.
    for i in 1:ka
        for j in 1:kb
            r = (i - 1) * kb + j
            for ip in 1:ka
                S[r, (ip - 1) * kb + j] += Sa[i, ip]
            end
            for jp in 1:kb
                S[r, (i - 1) * kb + jp] += Sb[j, jp]
            end
        end
    end
    return (α, S)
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
    blocks = map(_full_block, d.components, component_names(d))
    return _kron_sum_ctmc(blocks)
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
    blocks = map(_full_block, d.alternatives, component_names(d))
    return _blockdiag_ctmc(blocks)
end

# A component's full generator (transient phases plus one absorbing state), its
# initial distribution, and its state names, tagged with the branch name so the
# joint states stay unique.
function _full_block(x, name::Symbol)
    m = _as_ctmc(PhaseType(_canonical(x)...))
    k = length(m.states) - 1
    names = Symbol[Symbol(name, :_, j) for j in 1:k]
    push!(names, Symbol(name, :_absorbed))
    return (names, m.Q, m.init)
end

function _kron_sum_ctmc(blocks)
    names, G, α = first(blocks)
    for (nb, Gb, αb) in Base.tail(blocks)
        names, G = _kron_sum((names, G), (nb, Gb))
        α = _kron(α, αb)
    end
    return CTMC(Tuple(names), G, α)
end

function _kron_sum((na, Ga), (nb, Gb))
    ka, kb = length(na), length(nb)
    T = _eltypes(Ga, Gb)
    names = Symbol[Symbol(a, :__, b) for a in na for b in nb]
    G = zeros(T, ka * kb, ka * kb)
    for i in 1:ka
        for j in 1:kb
            r = (i - 1) * kb + j
            for ip in 1:ka
                G[r, (ip - 1) * kb + j] += Ga[i, ip]
            end
            for jp in 1:kb
                G[r, (i - 1) * kb + jp] += Gb[j, jp]
            end
        end
    end
    return (names, G)
end

function _blockdiag_ctmc(blocks)
    names = reduce(vcat, first.(blocks))
    generators = getindex.(blocks, 2)
    G = _blockdiag(_promoted(map(eltype, generators)...), generators)
    α = first(blocks)[3]
    init = vcat(α, zeros(eltype(α), length(names) - length(α)))
    return CTMC(Tuple(names), G, init)
end

# --- small Base-only array helpers ------------------------------------------

_kron(a::AbstractVector, b::AbstractVector) = [x * y for x in a for y in b]

function _blockdiag(T::Type, mats)
    total = sum(size(m, 1) for m in mats)
    out = zeros(T, total, total)
    offset = 0
    for m in mats
        k = size(m, 1)
        out[(offset + 1):(offset + k), (offset + 1):(offset + k)] .= m
        offset += k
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
