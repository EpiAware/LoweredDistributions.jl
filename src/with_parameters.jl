# Structure-preserving parameter edits for lowered objects.
#
# `with_parameters` rebuilds a lowering with new CONTINUOUS parameters while
# keeping its STRUCTURE — phase count, transition topology, state set — fixed.
# It is pure (no `with_parameters!`: the structure lives in the type, so a
# functional rebuild is the right model and the AD-friendly one), type-stable,
# and allocation-light, so it is the operation a gradient-based fitting loop
# runs inside the differentiated region: `lower` once to choose the structure,
# then `with_parameters` the continuous parameters under the sampler.
# `parameters` is the read-back pair, with
# `with_parameters(l, parameters(l)) == l`.
#
# `with_parameters` takes a `NamedTuple` with per-type keys.
# `_flat` and `_unflatten` are the flat form of the same parameters, whose
# `eltype` carries the AD dual; the ComposedDistributions extension exposes them
# as `flat_dimension` and `reconstruct`. Each lowered type has ONE canonical
# flat ordering: the rates for `ErlangChain`, `Coxian` and `CTMC`, `[α; vec(S)]`
# for `PhaseType`, and `[rates; multipliers]` for `PiecewiseCTMC`.

@doc """
The continuous parameters of a lowered object as a `NamedTuple`, its structure
held fixed. Paired with [`with_parameters`](@ref): `with_parameters(l, parameters(l)) == l`.

The keys are per lowered type:

  - [`ErlangChain`](@ref), [`Coxian`](@ref), [`CTMC`](@ref): `(; rates)` — the
    per-stage / per-phase / per-transition rates. For a `CTMC` these are the
    existing (structurally present) off-diagonal rates only, in row-major order.
  - [`PhaseType`](@ref): `(; α, S)` — the raw initial distribution and
    sub-generator entries.
  - [`PhaseTypeDist`](@ref): the keys of its `PhaseType`; the occurrence
    probability is held fixed.

# Arguments

  - `l`: the lowered object to read parameters from.

# Examples

```jldoctest
using LoweredDistributions, Distributions

e = lower(Gamma(3.0, 1.0))      # a 3-stage ErlangChain, structure fixed
p = LoweredDistributions.parameters(e)  # (; rates = [...]) — the per-stage rates
LoweredDistributions.with_parameters(e, p) == e  # the round-trip this pairs with

# output

true
```

# See also

  - [`with_parameters`](@ref): the structure-preserving rebuild this inverts.
"""
function parameters end

@doc """
Rebuild a lowered object with new continuous `params`, preserving its structure
(phase count, transition topology, state set). Pure — it returns a new object
of the same concrete type and never mutates `l`.

`params` is a `NamedTuple` matching [`parameters`](@ref)'s keys for `l`'s type.
Editing an existing `CTMC` transition is a parameter change; introducing a new
one is a structural change and needs a fresh `lower`.
The rebuild goes through the object's own constructor, so its validity checks (a
`PhaseType`'s `α` summing to one and `S` being a sub-generator, a `CTMC`'s rows
summing to zero) still apply — `with_parameters` enforces nothing beyond them.
The `eltype` of the values flows into the rebuilt object, so a differentiated
parameter carries straight through.

With ComposedDistributions loaded, `ComposedDistributions.reconstruct(l, x)`
rebuilds a lowered object from a flat vector `x`, which is the form a fitting
loop uses.

# Arguments

  - `l`: the lowered object whose structure to preserve.
  - `params`: a `NamedTuple` of new continuous values.

# Examples

```jldoctest
using LoweredDistributions, Distributions

e = lower(Gamma(3.0, 1.0))              # a 3-stage ErlangChain, structure fixed
e2 = LoweredDistributions.with_parameters(e, (; rates = [0.5]))  # new per-stage rate
LoweredDistributions.parameters(e2)     # (; rates = [0.5])

# output

(rates = [0.5],)
```

# See also

  - [`parameters`](@ref): the read-back pair, `with_parameters(l, parameters(l)) == l`.
  - [`lower`](@ref): chooses the structure `with_parameters` then holds fixed.
"""
function with_parameters end

# --- ErlangChain: one rate per ChainStage, in stage order --------------------

parameters(e::ErlangChain) = (; rates = [s.rate for s in e.stages])

function _unflatten(e::ErlangChain, rates::AbstractVector)
    n = length(e.stages)
    length(rates) == n || throw(
        ArgumentError(
            "an ErlangChain with $n stage(s) needs $n rate(s); got " *
                "$(length(rates))"
        )
    )
    stages = [
        ChainStage(s.name, rates[i], s.stages)
            for (i, s) in enumerate(e.stages)
    ]
    return ErlangChain(stages)
end

_flat(e::ErlangChain) = parameters(e).rates

with_parameters(e::ErlangChain, nt::NamedTuple) = _unflatten(e, nt.rates)

# --- Coxian: one rate per phase; probs are structural (continue/absorb) ------

parameters(c::Coxian) = (; rates = c.rates)

function _unflatten(c::Coxian, rates::AbstractVector)
    length(rates) == length(c.rates) || throw(
        ArgumentError(
            "a Coxian with $(length(c.rates)) phase(s) needs " *
                "$(length(c.rates)) rate(s); got $(length(rates))"
        )
    )
    return Coxian(rates, c.probs)
end

_flat(c::Coxian) = c.rates

with_parameters(c::Coxian, nt::NamedTuple) = _unflatten(c, nt.rates)

# --- PhaseType: raw (α, S) entries -------------------------------------------

parameters(p::PhaseType) = (; α = p.α, S = p.S)

_flat(p::PhaseType) = vcat(p.α, vec(p.S))

with_parameters(p::PhaseType, nt::NamedTuple) = PhaseType(nt.α, nt.S)

function _unflatten(p::PhaseType, x::AbstractVector)
    k = length(p.α)
    length(x) == k + k * k || throw(
        ArgumentError(
            "a PhaseType with $k phase(s) needs $(k + k * k) entries " *
                "([α; vec(S)]); got $(length(x))"
        )
    )
    α = x[1:k]
    S = reshape(x[(k + 1):(k + k * k)], k, k)
    return PhaseType(α, S)
end

# --- PhaseTypeDist: its phase type, with the occurrence held fixed -----------

parameters(d::PhaseTypeDist) = parameters(d.pt)

function with_parameters(d::PhaseTypeDist, nt::NamedTuple)
    return PhaseTypeDist(with_parameters(d.pt, nt), d.occurrence)
end

_flat(d::PhaseTypeDist) = _flat(d.pt)

function _unflatten(d::PhaseTypeDist, x::AbstractVector)
    return PhaseTypeDist(_unflatten(d.pt, x), d.occurrence)
end

# --- CTMC: existing off-diagonal transition rates, row-major -----------------

# The positions of the transitions, row by row. They are kept apart from the
# rates, so that a transition whose rate is set to zero can be set again.
function _ctmc_transitions(m::CTMC)
    return m.transitions === nothing ? _nonzero_rates(m.Q) : m.transitions
end
function _nonzero_rates(Q::AbstractMatrix)
    n = size(Q, 1)
    ix = Tuple{Int, Int}[]
    for i in 1:n, j in 1:n
        i != j && !iszero(Q[i, j]) && push!(ix, (i, j))
    end
    return ix
end

parameters(m::CTMC) = (; rates = [m.Q[i, j] for (i, j) in _ctmc_transitions(m)])

# The new rate for position `(i, j)`, or zero where that transition is absent.
# A linear scan over the (short) transition list keeps this differentiable and
# type-stable — both branches return an `eltype(rates)` — where a Dict lookup
# would not.
function _ctmc_rate_at(ix, rates::AbstractVector, i::Int, j::Int)
    e = findfirst(==((i, j)), ix)
    return e === nothing ? zero(eltype(rates)) : rates[e]
end

function _unflatten(m::CTMC, rates::AbstractVector)
    ix = _ctmc_transitions(m)
    length(rates) == length(ix) || throw(
        ArgumentError(
            "this CTMC has $(length(ix)) transition(s); got $(length(rates)) " *
                "rate(s). `with_parameters` edits existing transitions only; " *
                "a new edge is a structural change, so re-`lower` for that."
        )
    )
    n = length(m.states)
    T = eltype(rates)
    # Rebuild the generator directly (NOT via `ctmc(specs...)`, whose Pair
    # vararg parsing does not differentiate under Enzyme), with the diagonal
    # recomputed as the negated row sum.
    #
    # Built with ELEMENT-TYPED comprehensions rather than `zeros(T, n, n)` plus
    # mutation. Both halves of that matter, and for different checks:
    #
    #   - a comprehension instead of `zeros`: for a non-concrete `T` — exactly
    #     the AD case, where a rate carries a dual — `zeros(T, dims...)` infers
    #     to a dimensionality-uncertain `Array`, and JET then reports a spurious
    #     `CTMC(::Tuple, ::Array{Float64, 3})` no-matching-method at the
    #     constructor call. A comprehension's rank is fixed by its loop shape,
    #     so the generator is always a `Matrix`. Same fix `PhaseType(::Coxian)`
    #     already carries.
    #   - the leading `T`: an untyped comprehension leaves the ELEMENT type to
    #     be inferred from the body, which Julia 1.11 (this package's lower
    #     bound) widens to `Matrix` — enough for JET, but it loses the
    #     `@inferred` type-stability guarantee the tests assert. Naming `T`
    #     pins the eltype by construction, so the result is a `Matrix{T}` on
    #     every supported version.
    offdiag = T[
        i == j ? zero(T) : _ctmc_rate_at(ix, rates, i, j)
            for i in 1:n, j in 1:n
    ]
    Q = T[
        i == j ? -sum(view(offdiag, i, :)) : offdiag[i, j]
            for i in 1:n, j in 1:n
    ]
    return CTMC(m.states, Q, m.init, ix)
end

_flat(m::CTMC) = parameters(m).rates

with_parameters(m::CTMC, nt::NamedTuple) = _unflatten(m, nt.rates)

# --- Fallback for any future lowering without a `with_parameters` rule -------

function with_parameters(l::AbstractLowering, params::NamedTuple)
    throw(
        ArgumentError(
            "no `with_parameters` rule is defined for a $(typeof(l)) " *
                "lowering. `with_parameters` is defined for ErlangChain, " *
                "Coxian, PhaseType and CTMC; a new lowering type needs its " *
                "own structure-preserving rebuild."
        )
    )
end

function parameters(l::AbstractLowering)
    throw(
        ArgumentError(
            "no `parameters` rule is defined for a $(typeof(l)) lowering."
        )
    )
end

# Value equality for lowered objects. The default `==` falls back to `===`
# (identity) for a struct holding an array, so two lowerings with equal contents
# would compare unequal; these field-wise methods make the `with_parameters(l,
# parameters(l)) == l` round-trip expressible, and let callers compare lowered
# objects by value generally.
function Base.:(==)(a::ChainStage, b::ChainStage)
    return a.name == b.name && a.rate == b.rate && a.stages == b.stages
end
Base.:(==)(a::ErlangChain, b::ErlangChain) = a.stages == b.stages
Base.:(==)(a::Coxian, b::Coxian) = a.rates == b.rates && a.probs == b.probs
Base.:(==)(a::PhaseType, b::PhaseType) = a.α == b.α && a.S == b.S
function Base.:(==)(a::CTMC, b::CTMC)
    return a.states == b.states && a.Q == b.Q && a.init == b.init
end
