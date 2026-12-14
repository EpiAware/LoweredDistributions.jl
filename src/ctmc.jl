# CTMC: the memoryless generator-matrix representation. Ported from
# CensoredDistributions.jl's `composers/recurrent/CTMCStates.jl`, trimmed to
# the leaf-scope surface — the generator type, the `ctmc(specs...)` builder,
# `_matrix_exp`, and `transition_probability`. The `RecurrentStates`
# conversion, the panel/jump-chain `logpdf`, and `rand` stay in the
# semi-Markov composer stack (out of scope for a Distributions-only package).

"""
A continuous-time Markov chain generator over states.

`CTMC` holds a transition-intensity (generator) matrix `Q` over an ordered set
of `states`. Off-diagonal `Q[i, j]` is the `i -> j` transition rate, and each
diagonal is `Q[i, i] = -sum_{j != i} Q[i, j]`. Holding times are exponential,
so the transition-probability matrix is `P(t) = exp(Q t)` in closed form (see
[`transition_probability`](@ref)).

The chain starts in the first state unless `init` gives an initial
distribution over the states.

Build it with [`ctmc`](@ref).

# See also

  - [`ctmc`](@ref): the constructor verb.
  - [`transition_probability`](@ref): the `exp(Q t)` kernel.
"""
struct CTMC{St <: Tuple, M <: AbstractMatrix, V <: Union{Nothing, AbstractVector}} <:
    AbstractLowering
    "Ordered state names; the `Q` rows / columns follow this order."
    states::St
    "The generator matrix (rows sum to zero)."
    Q::M
    "The initial distribution over the states, or `nothing` to start in the first state."
    init::V

    function CTMC(
            states::St, Q::M, init::V
        ) where {St <: Tuple, M <: AbstractMatrix, V <: Union{Nothing, AbstractVector}}
        n = length(states)
        size(Q) == (n, n) || throw(
            ArgumentError(
                "the generator matrix must be $(n)x$(n) for $(n) states; got " *
                    "$(size(Q))"
            )
        )
        all(s -> s isa Symbol, states) ||
            throw(ArgumentError("every state name must be a Symbol"))
        _validate_generator(Q)
        _validate_init(init, n)
        return new{St, M, V}(states, Q, init)
    end
end

CTMC(states::Tuple, Q::AbstractMatrix) = CTMC(states, Q, nothing)

_validate_init(::Nothing, n::Int) = nothing
function _validate_init(init::AbstractVector, n::Int)
    length(init) == n || throw(
        ArgumentError("the initial distribution needs $n entries; got $(length(init))")
    )
    all(>=(0), init) ||
        throw(ArgumentError("the initial distribution must be non-negative"))
    isapprox(sum(init), 1; atol = 1.0e-8) ||
        throw(ArgumentError("the initial distribution must sum to one; got $(sum(init))"))
    return nothing
end

# A generator matrix has non-negative off-diagonals and zero-sum rows.
function _validate_generator(Q::AbstractMatrix)
    n = size(Q, 1)
    for i in 1:n
        rowsum = zero(eltype(Q))
        for j in 1:n
            if i != j
                Q[i, j] >= -1.0e-9 || throw(
                    ArgumentError(
                        "off-diagonal generator rates must be non-negative; " *
                            "Q[$i, $j] = $(Q[i, j])"
                    )
                )
                rowsum += Q[i, j]
            end
        end
        isapprox(Q[i, i], -rowsum; atol = 1.0e-6) || throw(
            ArgumentError(
                "generator row $i must sum to zero (diagonal = -sum of " *
                    "off-diagonals); got Q[$i, $i] = $(Q[i, i]), -rowsum = $(-rowsum)"
            )
        )
    end
    return nothing
end

"""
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
function _init_vector(init, states)
    entries = init isa NamedTuple ? collect(pairs(init)) : collect(init)
    T = promote_type(Float64, map(e -> typeof(last(e)), entries)...)
    v = zeros(T, length(states))
    for (name, p) in entries
        i = findfirst(==(name), states)
        i === nothing && throw(
            ArgumentError("the initial distribution names `:$name`, which is not a state")
        )
        v[i] += p
    end
    return v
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
    rate >= 0 || throw(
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

"""
    state_index(m::CTMC, s::Symbol)

The index of state `s` in `m.states`, or `nothing` if `s` is not present.

# Arguments

  - `m`: the [`CTMC`](@ref) model.
  - `s`: the state name to look up.

# Examples

```jldoctest
using LoweredDistributions

m = ctmc(:well => (:ill => 0.2), :ill => (:well => 0.3, :dead => 0.1))
state_index(m, :ill)

# output

2
```
"""
state_index(m::CTMC, s::Symbol) = findfirst(==(s), m.states)

"""
The transition-probability matrix `P(t) = exp(Q t)` of a [`CTMC`](@ref) over a
time gap `t`.

`P[i, j]` is the probability of being in state `j` a time `t` after being in
state `i`, marginalising over every intermediate jump.

# Examples

```jldoctest
using LoweredDistributions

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
    return _matrix_exp(m.Q .* t)
end

# The indices of the absorbing states: those whose generator row is zero.
function _absorbing_states(m::CTMC)
    n = length(m.states)
    return [i for i in 1:n if all(j -> abs(m.Q[i, j]) <= 1.0e-12, 1:n)]
end

function _state_index(m::CTMC, s::Symbol, role::String)
    i = state_index(m, s)
    i === nothing && throw(
        ArgumentError("$role `:$s` is not a state of this CTMC; states are $(m.states)")
    )
    return i
end

"""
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
        m::CTMC, outcome::Symbol, t::Real; from::Union{Nothing, Symbol} = nothing
    )
    t >= 0 || throw(ArgumentError("the time horizon must be non-negative; got $t"))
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
function _long_run_absorption(m::CTMC, j::Int)
    absorbing = _absorbing_states(m)
    T = eltype(m.Q)
    p = [k == j ? one(T) : zero(T) for k in axes(m.Q, 1)]
    transient = [k for k in axes(m.Q, 1) if !(k in absorbing)]
    isempty(transient) && return p
    A = -m.Q[transient, transient]
    b = m.Q[transient, j]
    x = try
        A \ b
    catch e
        e isa SingularException || rethrow()
        throw(
            ArgumentError(
                "the long-run absorption probability needs absorption to be certain " *
                    "from every transient state; this chain has a closed class that " *
                    "never absorbs. Give a time horizon `t` instead."
            )
        )
    end
    p[transient] .= x
    return p
end

function _checked_outcome(m::CTMC, outcome::Symbol)
    j = _state_index(m, outcome, "the outcome")
    j in _absorbing_states(m) || throw(
        ArgumentError(
            "the outcome `:$outcome` is not absorbing: an outcome is an absorbing " *
                "state, one with no outgoing transitions."
        )
    )
    return j
end

# Any lowering as a `CTMC`: a chain is its generator over the phases plus one
# absorbing `:absorbed` state, with the phase-type's own initial distribution.
# Built with element-typed comprehensions so the generator is always a `Matrix`.
_as_ctmc(m::CTMC) = m
function _as_ctmc(l::AbstractChainTrick)
    pt = PhaseType(l)
    k = length(pt.α)
    T = promote_type(eltype(pt.α), eltype(pt.S), Float64)
    Q = T[
        if i > k
            zero(T)
        elseif j <= k
            pt.S[i, j]
        elseif j == k + 1
            -sum(view(pt.S, i, :))
        else
            zero(T)
        end
            for i in 1:(k + 1), j in 1:(k + 1)
    ]
    init = T[i <= k ? pt.α[i] : zero(T) for i in 1:(k + 1)]
    states = (ntuple(i -> Symbol("phase_", i), k)..., :absorbed)
    return CTMC(states, Q, init)
end

# Thin a lowering: with probability `p` the event happens as before, and with
# probability `1 - p` it never does. The second case starts in an absorbing
# `:noevent` state, added if the chain has none, and a chain thinned twice keeps
# one sink.
function _thinned(m::CTMC, p::Real)
    0 <= p <= 1 || throw(ArgumentError("a thinning probability must be in [0, 1]; got $p"))
    n = length(m.states)
    T = promote_type(eltype(m.Q), typeof(p), Float64)
    init0 = T[i == 1 ? one(T) : zero(T) for i in 1:n]
    m.init === nothing || (init0 = T[m.init[i] for i in 1:n])
    sink = state_index(m, :noevent)
    if sink === nothing
        Q = T[i <= n && j <= n ? m.Q[i, j] : zero(T) for i in 1:(n + 1), j in 1:(n + 1)]
        init = T[i <= n ? p * init0[i] : one(T) - p for i in 1:(n + 1)]
        return CTMC((m.states..., :noevent), Q, init)
    end
    init = T[i == sink ? p * init0[i] + (one(T) - p) : p * init0[i] for i in 1:n]
    return CTMC(m.states, m.Q, init)
end

# `LinearAlgebra.exp` is not used because it has no method for ForwardDiff Duals
# or ReverseDiff tracked values, which `lower` is differentiated through.
# Matrix exponential via scaling-and-squaring with a Taylor inner series, using
# LinearAlgebra's `*` (BLAS gemm for `Matrix{Float64}`) — proven to
# differentiate correctly at all sizes under Mooncake and Enzyme, so this is
# not rewritten as a BLAS-free loop. The squaring count `s` and the
# convergence break are plain scalar control flow: comparisons and
# `ceil(Int, ...)` on a Dual/TrackedReal already collapse to plain numbers
# under ForwardDiff / ReverseDiff, and Enzyme / Mooncake run the primal pass
# on plain `Float64` regardless, so no extra AD-stripping is needed here.
function _matrix_exp(A::AbstractMatrix)
    n = size(A, 1)
    T = promote_type(eltype(A), Float64)
    nrm = maximum(sum(abs, A; dims = 2))
    s = max(0, ceil(Int, log2(nrm + eps())))
    B = A ./ (2^s)
    E = Matrix{T}(I, n, n)
    term = Matrix{T}(I, n, n)
    for k in 1:30
        term = (term * B) ./ k
        E = E .+ term
        maximum(abs, term) < 1.0e-15 && break
    end
    for _ in 1:s
        E = E * E
    end
    return E
end


# `exp(A) - I` without the cancellation of subtracting the identity: the Taylor
# series starts at the linear term, and each squaring uses
# `expm1(2B) = 2 expm1(B) + expm1(B)^2`. This keeps the left tail of a
# phase-type cdf accurate, where `1 - ccdf` would lose every digit.
function _matrix_expm1(A::AbstractMatrix)
    n = size(A, 1)
    T = promote_type(eltype(A), Float64)
    nrm = maximum(sum(abs, A; dims = 2))
    s = max(0, ceil(Int, log2(nrm + eps())))
    B = A ./ (2^s)
    term = Matrix{T}(I, n, n)
    M = zeros(T, n, n)
    for k in 1:30
        term = (term * B) ./ k
        M = M .+ term
        maximum(abs, term) < 1.0e-17 && break
    end
    for _ in 1:s
        M = 2 .* M .+ M * M
    end
    return M
end

# `exp(A)` as `(E, logscale)` with `exp(A) = E * exp(logscale)` and
# `maximum(abs, E) = 1`, rescaling after each squaring so a large time does not
# underflow before its logarithm is taken.
function _matrix_exp_scaled(A::AbstractMatrix)
    n = size(A, 1)
    T = promote_type(eltype(A), Float64)
    nrm = maximum(sum(abs, A; dims = 2))
    s = max(0, ceil(Int, log2(nrm + eps())))
    B = A ./ (2^s)
    E = Matrix{T}(I, n, n)
    term = Matrix{T}(I, n, n)
    for k in 1:30
        term = (term * B) ./ k
        E = E .+ term
        maximum(abs, term) < 1.0e-15 && break
    end
    logscale = zero(T)
    for _ in 1:s
        E = E * E
        logscale = 2 * logscale
        c = maximum(abs, E)
        E = E ./ c
        logscale = logscale + log(c)
    end
    return E, logscale
end

function Base.show(io::IO, m::CTMC)
    print(io, "CTMC(", length(m.states), " states)")
    return nothing
end

function Base.show(io::IO, ::MIME"text/plain", m::CTMC)
    println(io, "CTMC continuous-time Markov chain")
    println(io, "  states: ", join(string.(m.states), ", "))
    m.init === nothing || println(
        io, "  initial: ",
        join(["$(s) @ $(round(p; digits = 4))" for (s, p) in zip(m.states, m.init) if p > 0], ", ")
    )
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

@doc """
    PhaseType(m::CTMC)

Read an absorbing [`CTMC`](@ref) as a canonical [`PhaseType`](@ref).

The absorbing state is the one whose generator row is all zero. The remaining
states are the transient phases, `S` is the generator restricted to them, and
`α` starts in the first transient state — the convention `lower(::Exponential)`
already follows.

A chain with no absorbing state, or with more than one, has no scalar time to
absorption. That is the shape `lower(::Parallel)` and `lower(::Choose)` produce,
and it throws here rather than returning a meaningless law.
"""
function _transient_init(m::CTMC, transient, ::Type{T}) where {T}
    m.init === nothing && return [i == 1 ? one(T) : zero(T) for i in eachindex(transient)]
    sum(m.init[transient]) ≈ 1 || throw(
        ArgumentError(
            "the chain starts in an absorbing state with positive probability, " *
                "so it is not a proper phase-type (the event may never happen)."
        )
    )
    return T.(m.init[transient])
end

function PhaseType(m::CTMC)
    n = length(m.states)
    absorbing = _absorbing_states(m)
    length(absorbing) == 1 || throw(
        ArgumentError(
            "a scalar phase-type needs exactly one absorbing state; this " *
                "$(n)-state CTMC has $(length(absorbing)). A joint CTMC from " *
                "Parallel or Choose has no scalar time to absorption."
        )
    )
    transient = [i for i in 1:n if i != only(absorbing)]
    isempty(transient) &&
        throw(ArgumentError("a phase type needs at least one transient state"))
    S = m.Q[transient, transient]
    T = eltype(S)
    α = _transient_init(m, transient, T)
    return PhaseType(α, S)
end
