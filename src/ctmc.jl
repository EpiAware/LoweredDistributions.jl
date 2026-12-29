# CTMC: the memoryless generator-matrix representation. Ported from
# CensoredDistributions.jl's `composers/recurrent/CTMCStates.jl`, trimmed to
# the leaf-scope surface — the generator type, the `ctmc(specs...)` builder,
# `matrix_exp`, and `transition_probability`. The `RecurrentStates`
# conversion, the panel/jump-chain `logpdf`, and `rand` stay in the
# semi-Markov composer stack (out of scope for a Distributions-only package).

@doc raw"""
A continuous-time Markov chain generator over states.

`CTMC` holds a transition-intensity (generator) matrix `Q` over an ordered set
of `states`. Off-diagonal `Q[i, j]` is the `i -> j` transition rate, and each
diagonal is `Q[i, i] = -sum_{j != i} Q[i, j]`. Holding times are exponential,
so the transition-probability matrix is `P(t) = exp(Q t)` in closed form (see
[`transition_probability`](@ref)).

The chain starts in the first state unless `init` gives an initial
distribution over the states.

The rates that are parameters are those above zero.
`transitions` lists them instead when some of them may be zero.

Build it with [`ctmc`](@ref).

# See also

  - [`ctmc`](@ref): the constructor verb.
  - [`transition_probability`](@ref): the `exp(Q t)` kernel.
"""
struct CTMC{
        St <: Tuple, M <: AbstractMatrix, V <: Union{Nothing, AbstractVector},
        P <: Union{Nothing, Vector{Tuple{Int, Int}}},
    } <: AbstractLowering
    "Ordered state names; the `Q` rows / columns follow this order."
    states::St
    "The generator matrix (rows sum to zero)."
    Q::M
    "The initial distribution over the states, or `nothing` to start in the " *
        "first state."
    init::V
    "The transitions `(from, to)`, row by row, whose rates are parameters, " *
        "or `nothing` for those with a rate above zero."
    transitions::P

    function CTMC(
            states::St, Q::M, init::V, transitions::P = nothing
        ) where {
            St <: Tuple, M <: AbstractMatrix,
            V <: Union{Nothing, AbstractVector},
            P <: Union{Nothing, Vector{Tuple{Int, Int}}},
        }
        n = length(states)
        size(Q) == (n, n) || throw(
            ArgumentError(
                "the generator matrix must be $(n)x$(n) for $(n) states; got " *
                    "$(size(Q))"
            )
        )
        all(s -> s isa Symbol, states) ||
            throw(ArgumentError("every state name must be a Symbol"))
        _check_different(states)
        _validate_generator(Q)
        _validate_init(init, n)
        return new{St, M, V, P}(states, Q, init, transitions)
    end
end

# By loops, because Enzyme cannot compile `allunique` over a tuple of names.
function _check_different(states::Tuple)
    for i in eachindex(states), j in 1:(i - 1)
        states[i] === states[j] && throw(
            ArgumentError(
                "every state name must be different; got " *
                    "$(repr(states[i])) twice"
            )
        )
    end
    return nothing
end

_validate_init(::Nothing, n::Int) = nothing
function _validate_init(init::AbstractVector, n::Int)
    length(init) == n || throw(
        ArgumentError(
            "the initial distribution needs $n entries; got $(length(init))"
        )
    )
    all(p -> primal(p) >= 0, init) ||
        throw(ArgumentError("the initial distribution must be non-negative"))
    isapprox(sum(init), 1; atol = 1.0e-8) ||
        throw(
        ArgumentError(
            "the initial distribution must sum to one; got $(sum(init))"
        )
    )
    return nothing
end

# A generator matrix has non-negative off-diagonals and zero-sum rows, up to
# rounding relative to the row's own rate.
function _validate_generator(Q::AbstractMatrix)
    n = size(Q, 1)
    for i in 1:n
        rowsum = zero(eltype(Q))
        for j in 1:n
            if i != j
                Q[i, j] >= -1.0e-9 * abs(Q[i, i]) || throw(
                    ArgumentError(
                        "off-diagonal generator rates must be non-negative; " *
                            "Q[$i, $j] = $(Q[i, j])"
                    )
                )
                rowsum += Q[i, j]
            end
        end
        isapprox(Q[i, i], -rowsum; rtol = 1.0e-6) || throw(
            ArgumentError(
                "generator row $i must sum to zero (diagonal = -sum of " *
                    "off-diagonals); got Q[$i, $i] = " *
                    "$(Q[i, i]), -rowsum = $(-rowsum)"
            )
        )
    end
    return nothing
end

@doc raw"""
    ctmc(specs::Pair...; init = nothing)

Build a [`CTMC`](@ref) from `from => (to => rate, ...)` transition-rate specs.

Pass `init` as a `NamedTuple` or a tuple of `state => probability` pairs to start from a distribution over states instead of the first state.

Each argument is `from => transitions`, where `transitions` lists the outgoing
`to => rate` edges of state `from` (a single edge or a tuple / NamedTuple of
them). The state order is the order of first appearance (each `from`, then any
`to`-only absorbing states).

# Arguments

  - `specs`: `from => transitions` pairs; `transitions` is a single `to =>
    rate` edge or a tuple / NamedTuple of `to => rate` edges (`rate >= 0`).

# Examples

```jldoctest
using LoweredDistributions
using LoweredDistributions: ctmc, transition_probability

model = ctmc(
    :well => (:ill => 0.2),
    :ill => (:well => 0.3, :dead => 0.1))
round.(transition_probability(model, 5.0); digits = 4)

# output

3×3 Matrix{Float64}:
 0.5956  0.2941  0.1102
 0.4412  0.3015  0.2573
 0.0     0.0     1.0
```

# See also

  - [`CTMC`](@ref): the model type.
  - [`transition_probability`](@ref): the `exp(Q t)` kernel.
"""
function ctmc(specs::Pair...; init = nothing)
    isempty(specs) && throw(ArgumentError("ctmc needs at least one state spec"))
    states = _collect_states((), specs...)
    n = length(states)
    T = _ctmc_rate_type(Float64, specs...)
    Q = zeros(T, n, n)::Matrix{T}
    _fill_specs!(Q, states, specs...)
    for i in 1:n
        rowsum = zero(T)
        for j in 1:n
            i == j && continue
            rowsum += Q[i, j]
        end
        Q[i, i] = -rowsum
    end
    return CTMC(states, Q, _init_vector(init, states))
end

# An initial distribution given by state name, as a `NamedTuple` or a tuple of
# `state => probability` pairs, as a vector in the order of `states`.
_init_vector(::Nothing, states) = nothing
_init_vector(init::NamedTuple, states) =
    _init_vector(keys(init), values(init), states)
function _init_vector(init, states)
    entries = Tuple(init)
    return _init_vector(map(first, entries), map(last, entries), states)
end
function _init_vector(names::Tuple, weights::Tuple, states)
    for name in names
        any(s -> s === name, states) || throw(
            ArgumentError(
                "the initial distribution names `:$name`, which is not a state"
            )
        )
    end
    T = promote_type(Float64, map(typeof, weights)...)
    return T[_weight_of(T, s, names, weights) for s in states]
end
_weight_of(::Type{T}, state, ::Tuple{}, ::Tuple{}) where {T} = zero(T)
function _weight_of(::Type{T}, state, names::Tuple, weights::Tuple) where {T}
    rest = _weight_of(T, state, Base.tail(names), Base.tail(weights))
    return state === first(names) ? rest + first(weights) : rest
end

_push_state(states::Tuple, s::Symbol) = s in states ? states : (states..., s)
function _push_state(::Tuple, s)
    return throw(ArgumentError("each state name must be a Symbol; got $s"))
end

_collect_edge_states(states::Tuple) = states
function _collect_edge_states(states::Tuple, edge::Pair, rest::Pair...)
    to = edge.first
    to isa Symbol ||
        throw(ArgumentError("each edge destination must be a Symbol"))
    return _collect_edge_states(_push_state(states, to), rest...)
end

_collect_states(states::Tuple) = states
function _collect_states(states::Tuple, spec::Pair, rest::Pair...)
    from = spec.first
    from isa Symbol ||
        throw(ArgumentError("each state name must be a Symbol; got $from"))
    s1 = _push_state(states, from)
    s2 = _collect_edge_states(s1, _ctmc_edges(spec.second)...)
    return _collect_states(s2, rest...)
end

# Promote the generator element type from the edge rate types, so a
# Dual/tracked rate widens `T` without ever entering an untyped container.
_ctmc_edges_rate_type(T::Type) = T
function _ctmc_edges_rate_type(T::Type, edge::Pair, rest::Pair...)
    return _ctmc_edges_rate_type(promote_type(T, typeof(edge.second)), rest...)
end

_ctmc_rate_type(T::Type) = T
function _ctmc_rate_type(T::Type, spec::Pair, rest::Pair...)
    T1 = _ctmc_edges_rate_type(T, _ctmc_edges(spec.second)...)
    return _ctmc_rate_type(T1, rest...)
end

_fill_edges!(::AbstractMatrix, ::Tuple, ::Int) = nothing
function _fill_edges!(
        Q::AbstractMatrix, states::Tuple, i::Int, edge::Pair, rest::Pair...
    )
    to, rate = edge
    primal(rate) >= 0 || throw(
        ArgumentError(
            "transition rate $(states[i]) -> $(to) must be non-negative; " *
                "got $rate"
        )
    )
    j = findfirst(==(to), states)::Int
    Q[i, j] += rate
    return _fill_edges!(Q, states, i, rest...)
end

_fill_specs!(::AbstractMatrix, ::Tuple) = nothing
function _fill_specs!(
        Q::AbstractMatrix, states::Tuple, spec::Pair, rest::Pair...
    )
    i = findfirst(==(spec.first), states)::Int
    _fill_edges!(Q, states, i, _ctmc_edges(spec.second)...)
    return _fill_specs!(Q, states, rest...)
end

# Normalise a state's transition spec to an iterable of `to => rate` edges.
_ctmc_edges(p::Pair) = (p,)
_ctmc_edges(t::Tuple) = t
_ctmc_edges(nt::NamedTuple) = map(=>, keys(nt), values(nt))

@doc raw"""
    state_index(m::CTMC, s::Symbol)

The index of state `s` in `m.states`, or `nothing` if `s` is not present.

# Arguments

  - `m`: the [`CTMC`](@ref) model.
  - `s`: the state name to look up.

# Examples

```jldoctest
using LoweredDistributions
using LoweredDistributions: ctmc, state_index

m = ctmc(:well => (:ill => 0.2), :ill => (:well => 0.3, :dead => 0.1))
state_index(m, :ill)

# output

2
```
"""
state_index(m::CTMC, s::Symbol) = findfirst(==(s), m.states)

@doc raw"""
The transition-probability matrix `P(t) = exp(Q t)` of a [`CTMC`](@ref) over a
time gap `t`.

`P[i, j]` is the probability of being in state `j` a time `t` after being in
state `i`, marginalising over every intermediate jump.

# Examples

```jldoctest
using LoweredDistributions
using LoweredDistributions: ctmc, transition_probability

model = ctmc(:well => (:ill => 0.2), :ill => (:well => 0.3, :dead => 0.1))
P = transition_probability(model, 2.0)
all(isapprox.(sum(P; dims = 2), 1.0))  # each row sums to one

# output

true
```

# See also

  - [`CTMC`](@ref): the model type.
"""
function transition_probability(m::CTMC, t::Real)
    t >= 0 || throw(ArgumentError("the time gap must be non-negative; got $t"))
    return matrix_exp(_together(m.Q, t))
end

# The indices of the absorbing states: those whose generator row is zero.
function _absorbing_states(m::CTMC)
    n = length(m.states)
    return [i for i in 1:n if all(j -> iszero(m.Q[i, j]), 1:n)]
end

function _state_index(m::CTMC, s::Symbol, role::String)
    i = state_index(m, s)
    i === nothing && throw(
        ArgumentError(
            "$role `:$s` is not a state of this CTMC; states are $(m.states)"
        )
    )
    return i
end

@doc raw"""
    absorption_probability(m::CTMC, outcome::Symbol, t::Real; from = nothing)
    absorption_probability(m::CTMC, outcome::Symbol; from = nothing)

The probability that the chain, started in state `from`, is absorbed in the
named `outcome` state by time `t`, or eventually when `t` is omitted.

`outcome` must name an absorbing state, one with no outgoing transitions.
Read it off by name instead of indexing the transition matrix by hand.
The long-run form solves the absorption probabilities of the transient states
directly, and assumes absorption is certain from `from`.

# Arguments

  - `m`: the chain.
  - `outcome`: the name of an absorbing state.
  - `t`: the time horizon (non-negative). Omit it for the long-run probability.
  - `from`: the starting state. By default the chain's initial distribution, which
    puts all mass on the first state unless `init` was given.

# Examples

```jldoctest
using LoweredDistributions
using LoweredDistributions: ctmc, absorption_probability

m = ctmc(:active => (:recovered => 0.3, :failed => 0.1))
p = absorption_probability(m, :recovered)  # the long-run share, 0.3 / (0.3 + 0.1)
isapprox(p, 0.75)

# output

true
```

# See also

  - [`transition_probability`](@ref): the full transition matrix at a time.
  - [`state_index`](@ref): the row and column of a named state.
"""
function absorption_probability(
        m::CTMC, outcome::Symbol, t::Real;
        from::Union{Nothing, Symbol} = nothing,
    )
    t >= 0 ||
        throw(ArgumentError("the time horizon must be non-negative; got $t"))
    isinf(t) && return absorption_probability(m, outcome; from)
    j = _checked_outcome(m, outcome)
    return _weighted_start(m, from, transition_probability(m, t)[:, j])
end

function absorption_probability(
        m::CTMC, outcome::Symbol; from::Union{Nothing, Symbol} = nothing
    )
    j = _checked_outcome(m, outcome)
    return _weighted_start(m, from, _long_run_absorption(m, j))
end

# The start weights: a named state, else the initial distribution, else the
# first state.
function _weighted_start(m::CTMC, from, p::AbstractVector)
    if from !== nothing
        return p[_state_index(m, from, "the start state")]
    end
    return m.init === nothing ? first(p) : sum(m.init .* p)
end

# The long-run probability of absorption in state `j`, from every state.
# Transient states are taken out one at a time, and the rates through each are
# shared among those left (Grassmann, Taksar and Heyman). It only adds and
# divides positive numbers, so the answer stays between zero and one however
# far apart the rates are.
function _long_run_absorption(m::CTMC, j::Int)
    absorbing = _absorbing_states(m)
    transient = [k for k in axes(m.Q, 1) if !(k in absorbing)]
    T = eltype(m.Q)
    n = length(transient)
    # The rates between transient states, then to `j` and to any other outcome.
    R = T[
        c <= n ? m.Q[transient[r], transient[c]] :
            c == n + 1 ? m.Q[transient[r], j] :
            _rate_to_others(m.Q, transient[r], absorbing, j)
            for r in 1:n, c in 1:(n + 2)
    ]
    leaving = Vector{T}(undef, n)
    for k in n:-1:1
        # The states still in come first, and the two outcomes last.
        left(c) = c < k || c > n
        out = zero(T)
        for c in 1:(n + 2)
            left(c) && (out += R[k, c])
        end
        out > 0 || _throw_never_absorbs(m.states[transient[k]])
        leaving[k] = out
        for r in 1:(k - 1), c in 1:(n + 2)
            left(c) && c != r && (R[r, c] += R[r, k] * R[k, c] / out)
        end
    end
    x = Vector{T}(undef, n)
    for k in 1:n
        total = R[k, n + 1]
        for c in 1:(k - 1)
            total += R[k, c] * x[c]
        end
        x[k] = total / leaving[k]
    end
    return T[
        k == j ? one(T) : k in absorbing ? zero(T) :
            x[searchsortedfirst(transient, k)] for k in axes(m.Q, 1)
    ]
end
function _rate_to_others(Q, i::Int, absorbing, j::Int)
    total = zero(eltype(Q))
    for k in absorbing
        k == j || (total += Q[i, k])
    end
    return total
end
@noinline function _throw_never_absorbs(state)
    throw(
        ArgumentError(
            "the long-run absorption probability needs every state to reach " *
                "an absorbing one, and `:$state` is in a set of states that " *
                "is never left. Give a finite time horizon `t` instead."
        )
    )
end

function _checked_outcome(m::CTMC, outcome::Symbol)
    j = _state_index(m, outcome, "the outcome")
    j in _absorbing_states(m) || throw(
        ArgumentError(
            "the outcome `:$outcome` is not absorbing: an outcome is an " *
                "absorbing " *
                "state, one with no outgoing transitions."
        )
    )
    return j
end

# The rate at which each transient state leaves for an absorbing one: the row
# shortfall of the sub-generator. Read entry by entry, as ReverseDiff cannot mix
# the result of a matrix product with plain numbers.
_exits(S::AbstractMatrix) = [-sum(view(S, i, :)) for i in axes(S, 1)]

# The generator over transient states with sub-generator `S` plus one absorbing
# state for each column of `exits`, the rates into it. `exits` comes from `S`,
# so `S` alone sets the element type.
function _with_absorbing(S::AbstractMatrix, exits::AbstractMatrix)
    T = promote_type(eltype(S), Float64)
    k, m = size(exits)
    return T[
        if i > k
            zero(T)
        elseif j <= k
            S[i, j]
        else
            exits[i, j - k]
        end
            for i in 1:(k + m), j in 1:(k + m)
    ]
end

# Any lowering as a `CTMC`: a chain is its generator over the phases plus one
# absorbing `:absorbed` state, with the phase-type's own initial distribution.
_as_ctmc(m::CTMC) = m
function _as_ctmc(l::AbstractChainTrick)
    pt = PhaseType(l)
    k = length(pt.α)
    Q = _with_absorbing(pt.S, reshape(_exits(pt.S), k, 1))
    states = (ntuple(i -> Symbol("phase_", i), k)..., :absorbed)
    return CTMC(states, Q, _padded(pt.α, 1))
end

# Start weights `x` followed by `n` zeros. They keep their own number type, as a
# model can differentiate them and not the rates.
function _padded(x::AbstractVector, n::Int)
    T = promote_type(eltype(x), Float64)
    return T[i <= length(x) ? x[i] : zero(T) for i in 1:(length(x) + n)]
end

# Thin a lowering: with probability `p` the event happens as before, and with
# probability `1 - p` it never does. The second case starts in an absorbing
# `:noevent` state, added if the chain has none, and a chain thinned twice keeps
# one sink.
function _thinned(m::CTMC, p::Real)
    0 <= primal(p) <= 1 || throw(
        ArgumentError("a thinning probability must be in [0, 1]; got $p")
    )
    states, Q, init0 = m.states, m.Q, _start(m)
    if state_index(m, :noevent) === nothing
        Q = _with_absorbing(Q, zeros(length(states), 1))
        states = (states..., :noevent)
        init0 = _padded(init0, 1)
    end
    T = promote_type(eltype(init0), typeof(p), Float64)
    init = T[
        s === :noevent ? p * x + (one(T) - p) : p * x
            for (s, x) in zip(states, init0)
    ]
    return CTMC(states, Q, init)
end

# A chain with a `:noevent` sink as the phase type of the delay given that the
# event occurs, and the probability that it does.
function _split_noevent(m::CTMC)
    sink, phases = something(state_index(m, :noevent)), _transient_states(m)
    length(m.states) == length(phases) + 2 || throw(
        ArgumentError(
            "the time to the event needs one absorbing state beside " *
                "`:noevent`; got the states $(m.states)"
        )
    )
    rates, entry = m.Q[phases, phases], _start(m)[phases]
    # The chance of the event from each phase, by which those who leave without
    # it are taken out of the starts and the rates. This is done when nobody
    # leaves too, as the derivative in the rate at which they do is not zero.
    ends = _state_beside(phases, sink)
    chance = _solve(-rates, m.Q[phases, ends])
    start = [entry[i] * chance[i] for i in eachindex(entry)]
    ratio(i, j) = primal(chance[i]) > 0 ? chance[j] / chance[i] :
        one(eltype(chance))
    S = [
        rates[i, j] * ratio(i, j)
            for i in axes(rates, 1), j in axes(rates, 2)
    ]
    occurrence = sum(start)
    primal(occurrence) > 0 || _throw_never_occurs()
    # Rounding can take a chance of one above it.
    above = max(primal(occurrence) - 1, 0.0)
    return PhaseType(start ./ occurrence, S), occurrence - above
end
# The one state of a chain that is neither in `phases` nor `sink`: its number is
# what theirs leave of the sum of them all.
function _state_beside(phases, sink)
    n = length(phases) + 2
    beside = n * (n + 1) ÷ 2 - sink
    for i in phases
        beside -= i
    end
    return beside
end
_throw_never_occurs() =
    throw(ArgumentError("the event never occurs, so there is no delay"))

function Base.show(io::IO, m::CTMC)
    print(io, "CTMC(", length(m.states), " states)")
    return nothing
end

function Base.show(io::IO, ::MIME"text/plain", m::CTMC)
    println(io, "CTMC continuous-time Markov chain")
    println(io, "  states: ", join(string.(m.states), ", "))
    if m.init !== nothing
        shown = [
            "$s @ $(round(p; digits = 4))"
                for (s, p) in zip(m.states, m.init) if p > 0
        ]
        println(io, "  initial: ", join(shown, ", "))
    end
    for i in 1:length(m.states), j in 1:length(m.states)

        i != j && m.Q[i, j] > 0 &&
            println(
            io, "  ", m.states[i], " -> ",
            m.states[j], " @ rate ", round(m.Q[i, j]; digits = 4)
        )
    end
    return nothing
end

# --- Absorbing CTMC -> canonical phase type ---------------------------------

@doc raw"""
    PhaseType(m::CTMC)

Read a [`CTMC`](@ref) with one absorbing state as a [`PhaseType`](@ref): the law
of the time until the chain is absorbed.

The absorbing state is the one whose generator row is all zero.
The other states are the phases, `S` is the generator restricted to them, and
`α` is the chain's initial distribution over them.

A chain with no absorbing state, or with more than one, throws an
`ArgumentError`.
"""
function PhaseType(m::CTMC)
    transient = _transient_states(m)
    absorbing = length(m.states) - length(transient)
    absorbing == 1 || throw(
        ArgumentError(
            "a scalar phase-type needs exactly one absorbing state; this " *
                "$(length(m.states))-state CTMC has $absorbing"
        )
    )
    isempty(transient) &&
        throw(ArgumentError("a phase type needs at least one transient state"))
    α = _start(m)[transient]
    sum(α) ≈ 1 || throw(
        ArgumentError(
            "the chain starts in an absorbing state with positive " *
                "probability, so it is not a proper phase-type (the event " *
                "may never happen)."
        )
    )
    return PhaseType(α, m.Q[transient, transient])
end
