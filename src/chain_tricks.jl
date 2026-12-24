# Concrete AbstractChainTrick representations. All three canonicalise to a
# PhaseType(α, S): a single Coxian conversion (ErlangChain -> Coxian -> the
# general absorbing-CTMC sub-generator view) so a backend (the Catalyst
# extension, or a later ODE/MTK one) can consume one shape regardless of which
# fit produced it.

@doc raw"""
An exact or moment-matched Erlang chain: [`compartment_stages`](@ref) wrapped
as an [`AbstractChainTrick`](@ref).

# See also

  - [`compartment_stages`](@ref): builds the wrapped stage vector.
  - [`lower`](@ref): the adaptive dispatch that returns this for `c² ≤ 1`.
"""
struct ErlangChain{S <: AbstractVector{<:ChainStage}} <: AbstractChainTrick
    "The per-step stages, in chain order."
    stages::S
end

function ErlangChain(d; kwargs...)
    return ErlangChain(compartment_stages(d; kwargs...))
end

function Base.show(io::IO, e::ErlangChain)
    k = sum(s.stages for s in e.stages)
    print(io, "ErlangChain(", k, " compartment", k == 1 ? "" : "s", ")")
    return nothing
end

@doc raw"""
A Coxian phase-type: `stages` exponential phases visited in order, each
absorbing with probability `1 - probs[i]` instead of continuing to phase `i +
1` (`probs[end]` is ignored — the last phase always absorbs on exit).

A sequential (never-branching) chain like this can only reach a squared
coefficient of variation `c² ≤ 1` (the same regime as [`ErlangChain`](@ref),
which it generalises to heterogeneous per-phase rates); an over-dispersed `c² >
1` delay needs the branching a general [`PhaseType`](@ref) allows (see
[`lower`](@ref)).

# See also

  - [`PhaseType`](@ref): `PhaseType(::Coxian)` gives the canonical
    `(α, S)` embedding.
"""
struct Coxian{R <: AbstractVector{<:Real}, P <: AbstractVector{<:Real}} <:
    AbstractChainTrick
    "Per-phase exit rate."
    rates::R
    "Per-phase probability of continuing to the next phase."
    probs::P

    function Coxian(rates::R, probs::P) where
        {R <: AbstractVector{<:Real}, P <: AbstractVector{<:Real}}
        k = length(rates)
        length(probs) == k ||
            throw(ArgumentError("rates and probs must have the same length"))
        k >= 1 || throw(ArgumentError("a Coxian needs at least one phase"))
        all(>(0), rates) ||
            throw(ArgumentError("Coxian rates must be positive; got $rates"))
        all(p -> 0 <= primal(p) <= 1, probs) ||
            throw(ArgumentError("Coxian probs must lie in [0, 1]"))
        return new{R, P}(rates, probs)
    end
end

# Concatenate an ErlangChain's stages into one Coxian: every sub-compartment
# continues on (prob 1) except the very last, which always absorbs. The rate
# element type is carried through from the stages so a differentiated rate
# survives (an ErlangChain built from an AD dual lowers to a dual-carrying
# Coxian, then PhaseType); the continue/absorb probabilities are structural
# (exactly 1 or 0) and stay `Float64`.
function Coxian(e::ErlangChain; max_phases::Int = _MAX_STAGES)
    foreach(s -> _check_stages(s.stages, max_phases), e.stages)
    T = mapreduce(s -> typeof(s.rate), promote_type, e.stages)
    rates = T[]
    for s in e.stages
        append!(rates, fill(s.rate, s.stages))
    end
    k = length(rates)
    probs = [i < k ? one(T) : zero(T) for i in 1:k]
    return Coxian(rates, probs)
end

function Base.show(io::IO, c::Coxian)
    print(io, "Coxian(", length(c.rates), " phases)")
    return nothing
end

@doc raw"""
A general phase-type distribution: an initial distribution `α` over
transient phases plus a sub-generator `S` (the absorbing continuous-time
Markov chain of a finite mixture / chain of exponential phases).

`α` sums to one; `S` has non-positive diagonal, non-negative off-diagonal, and
row sums `≤ 0` (the shortfall `-sum(S[i, :])` is phase `i`'s exit rate to the
absorbing state).

# See also

  - [`Coxian`](@ref), [`ErlangChain`](@ref): narrower representations this
    type generalises; both convert here via `PhaseType(::Coxian)` /
    `PhaseType(::ErlangChain)`.
  - [`lower`](@ref): the adaptive dispatch that returns this for `c² > 1`.
"""
struct PhaseType{A <: AbstractVector{<:Real}, M <: AbstractMatrix{<:Real}} <:
    AbstractChainTrick
    "Initial distribution over phases."
    α::A
    "Sub-generator over the transient phases."
    S::M

    function PhaseType(
            α0::AbstractVector{<:Real}, S0::AbstractMatrix{<:Real}
        )
        α, S = _dense(α0), _dense(S0)
        k = length(α)
        size(S) == (k, k) || throw(
            ArgumentError(
                "S must be $(k)x$(k) for $(k) phases; got $(size(S))"
            )
        )
        isapprox(sum(α), 1; atol = 1.0e-8) ||
            throw(ArgumentError("α must sum to one; got sum = $(sum(α))"))
        all(x -> x >= -1.0e-9, α) ||
            throw(ArgumentError("α entries must be non-negative"))
        _validate_subgenerator(S)
        return new{typeof(α), typeof(S)}(α, S)
    end
end

# A sub-generator: non-negative off-diagonals, negative diagonals, and row
# sums <= 0 (the shortfall leaks to the absorbing state). The allowance for
# rounding is relative to the row's own rate, so slow chains are checked as
# strictly as fast ones.
function _validate_subgenerator(S::AbstractMatrix)
    n = size(S, 1)
    for i in 1:n
        S[i, i] < 0 ||
            throw(ArgumentError("S[$i, $i] must be negative; got $(S[i, i])"))
        rowsum = zero(eltype(S))
        for j in 1:n
            if i != j
                S[i, j] >= 1.0e-9 * S[i, i] || throw(
                    ArgumentError(
                        "off-diagonal sub-generator rates must be " *
                            "non-negative; S[$i, $j] = $(S[i, j])"
                    )
                )
                rowsum += S[i, j]
            end
        end
        rowsum <= -S[i, i] * (1 + 1.0e-6) || throw(
            ArgumentError(
                "sub-generator row $i sums to more than its exit rate " *
                    "allows: off-diagonal sum $rowsum > $(-S[i, i])"
            )
        )
    end
    stuck = _stuck_phase(S)
    stuck == 0 || throw(
        ArgumentError(
            "phase $stuck can never reach the end, so the delay would never " *
                "finish; every phase needs a way out through the others"
        )
    )
    return nothing
end

# The first phase that cannot reach the end, or zero. A phase can when it leaves
# to the end, up to rounding, or moves to one that can.
function _stuck_phase(S::AbstractMatrix)
    n = size(S, 1)
    finishes = fill(false, n)
    for i in 1:n
        exit = zero(eltype(S))
        for j in 1:n
            exit -= S[i, j]
        end
        finishes[i] = exit > -1.0e-9 * S[i, i]
    end
    for _ in 1:n, i in 1:n, j in 1:n
        i != j && finishes[j] && S[i, j] > 0 && (finishes[i] = true)
    end
    for i in 1:n
        finishes[i] || return i
    end
    return 0
end

function PhaseType(c::Coxian)
    k = length(c.rates)
    T = promote_type(eltype(c.rates), eltype(c.probs))
    # Build α and S with comprehensions rather than `zeros(T, dims...)`: for an
    # abstractly-typed Coxian `T = promote_type(...)` is not a concrete type,
    # and
    # `zeros(T, k, k)` then infers to a dimensionality-uncertain `Array` (JET
    # reports a spurious `PhaseType(::Any, ::Array{Float64, 3})` no-matching-
    # method at the constructor call). A comprehension's rank is fixed by its
    # loop shape, so the sub-generator is always a `Matrix`.
    α = [i == 1 ? one(T) : zero(T) for i in 1:k]
    S = [
        i + 1 == j ? c.rates[i] * c.probs[i] :
            (i == j ? -c.rates[i] : zero(T)) for i in 1:k, j in 1:k
    ]
    return PhaseType(α, S)
end

PhaseType(e::ErlangChain; max_phases::Int = _MAX_STAGES) =
    PhaseType(Coxian(e; max_phases))
PhaseType(p::PhaseType) = p

function Base.show(io::IO, p::PhaseType)
    print(io, "PhaseType(", length(p.α), " phases)")
    return nothing
end
