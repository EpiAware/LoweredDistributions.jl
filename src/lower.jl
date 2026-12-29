# The lower(dist) dispatch table: distribution-shaped input -> AbstractLowering.

@doc raw"""
    lower(dist)

Lower a `Distribution` (or any distribution-shaped object defining
`Statistics.mean` and `Statistics.var`) to a backend-agnostic dynamical-systems
representation (an [`AbstractLowering`](@ref)).

  - `Exponential` lowers to a two-state degenerate [`CTMC`](@ref) (`on ->
    absorbed` at the exponential's rate) — the trivial case of the CTMC fast
    path.
  - `Gamma` (including integer-shape Erlang) lowers to an [`ErlangChain`](@ref)
    when `c² = var / mean² ≤ 1` (always true for `shape ≥ 1`), and to a
    two-phase hyperexponential [`PhaseType`](@ref) otherwise.
  - Any other `Distribution` lowers by its mean and variance: an
    [`ErlangChain`](@ref) for `c² ≤ 1`, a hyperexponential [`PhaseType`](@ref)
    for `c² > 1`. Every other feature of the law (its skewness, its tail, its
    family) is dropped.

An `ErlangChain` has a whole number of stages, so it is exact only for a
`Gamma` with an integer shape.
For any other delay with `c² ≤ 1` its mean is exact and its variance is as near
as rounding `1 / c²` to a whole number of stages allows.
The variance is furthest off for a delay with few stages: `Gamma(1.4999, 1.0)`
lowers to one stage, with a variance half as large again.

Which representation comes back therefore depends on `dist`'s value, not only
on its type, so this method's return type is a `Union`. When the structural
parameter is fixed — the usual fitting case, where the phase count is held
constant and only the continuous rate is inferred — the branch is decided at
compile time, the `Union` folds to that one concrete type, and `lower(dist)`
differentiates on every backend (Enzyme included). Fix the structural
parameter and the result carries an AD dual through its rate. When the
structural parameter itself varies at runtime the `Union` is genuine; reach
for `lower(dist, PhaseType)` below, the unconditionally type-stable form.

# Arguments

  - `dist`: the `Distribution` to lower.

# Examples

```jldoctest
using LoweredDistributions, Distributions

lower(Exponential(2.0))               # CTMC(2 states)
lower(Gamma(3.0, 1.5))                # ErlangChain(3 compartments)
lower(Gamma(0.5, 1.0))                # PhaseType(2 phases), c² = 2 > 1

# output

PhaseType(2 phases)
```

# See also

  - [`AbstractLowering`](@ref), [`AbstractChainTrick`](@ref): the hierarchy.
  - [`ctmc`](@ref), [`ErlangChain`](@ref), [`PhaseType`](@ref): the
    representations this dispatches to.
"""
function lower(d::Exponential)
    rate = _in_range(inv(scale(d)))
    return ctmc(:on => (:absorbed => rate))
end

function lower(d::Gamma)
    scv = _held_choice(1 / shape(d))
    scv <= 1 && return ErlangChain(compartment_stages(d; moment_match = true))
    # Build the hyperexponential PhaseType directly rather than via
    # `lower(d)`, whose own `Union{ErlangChain, PhaseType}` return type
    # would leak into this branch: with a fixed (constant) shape each branch
    # here is then a single concrete type, so the whole method folds to that
    # type and differentiates under Enzyme (see the AD-stability note below).
    return _hyperexponential_fit(mean(d), scv)
end

function lower(m::AbstractLowering)
    throw(
        ArgumentError(
            "$(typeof(m)) is already an AbstractLowering; `lower` expects a " *
                "distribution-shaped object."
        )
    )
end

function lower(d)
    m, scv = _two_moments(d, "lower(dist)")
    scv <= 1 && return ErlangChain(compartment_stages(d; moment_match = true))
    return _hyperexponential_fit(m, scv)
end

@doc raw"""
    lower(dist::Truncated)

Refuse to lower a `Truncated` distribution.

Truncation conditions on the event being observed within a window: it
reweights the underlying law by the probability mass inside that window,
a change of measure over the whole path rather than a memoryless dwell
time. A dynamical-systems lowering has no image for that — there is no
compartment structure whose absorption time is "the untruncated delay,
given it falls in `[lower, upper]`". Lower the untruncated delay directly
(`lower(dist.untruncated)`) if the latent process, not the truncated
observation, is what is wanted.

# Arguments

  - `dist`: the `Truncated` distribution.

# Examples

```jldoctest
julia> using LoweredDistributions, Distributions

julia> try
           lower(truncated(Gamma(3.0, 1.5); upper = 10.0))
       catch e
           e isa ArgumentError
       end
true
```

# See also

  - [`lower`](@ref): the general dispatch this refusal specialises.
"""
function lower(d::Truncated)
    throw(
        ArgumentError(
            "cannot lower a truncated delay: truncation conditions on when " *
                "the event is seen, which no chain of stages does. Lower the " *
                "delay behind it with `lower(dist.untruncated)`, or, when " *
                "truncation only keeps the delay positive, use a positive " *
                "family with the same mean and variance, such as a Gamma"
        )
    )
end

lower(d::Truncated, ::Type{PhaseType}; kwargs...) = lower(d)

# Whether a leaf is a defective law, one where the event may never happen. A
# defective law has no `PhaseType` form; extensions add methods for the leaf
# types that can be defective.
_is_defective(::Any) = false

@doc raw"""
    lower(dist, ::Type{PhaseType}; phases = nothing, max_phases = 1_000)

Lower `dist` to the canonical [`PhaseType`](@ref) `(α, S)` form, whatever its
dispersion — the type-stable lowering, and the one to differentiate through.

`lower(dist)` picks its representation from `dist`'s value (an
[`ErlangChain`](@ref) for `c² ≤ 1`, a [`PhaseType`](@ref) for `c² > 1`, a
[`CTMC`](@ref) for an `Exponential`), so its return type is a `Union` that
only resolves at runtime. With a fixed structural parameter that `Union` folds
to a single concrete branch and `lower(dist)` itself differentiates on every
backend — an [`ErlangChain`](@ref) now carries its rate's element type through
to the canonical `(α, S)`, so the `c² ≤ 1` branch takes an AD dual too. This
method is for when the structure varies at runtime (the `Union` is then
genuine, and Enzyme cannot analyse it), or when you want the canonical
`(α, S)`, or a fixed phase count via `phases`, directly. It always returns the
same concrete type regardless of the value, so it never depends on the branch
folding, and differentiates on every backend the package tests (ForwardDiff,
ReverseDiff, both Mooncake modes, both Enzyme modes).

The fit is the same two-moment fit `lower` performs — an Erlang chain of
`round(1 / c²)` phases for `c² ≤ 1`, the balanced-means hyperexponential for
`c² > 1` — so the phase-type agrees with `PhaseType(lower(dist))` to
floating-point tolerance wherever that conversion exists. It is not always
bit-identical: for an exact Exponential/Erlang leaf, `compartment_stages`
reads the rate straight off the distribution's scale (`1 / θ`), while this
method recomputes it from the moments (`k / mean(dist)`), which can differ in
the last unit in the last place. The structure — phase count, chain shape,
matched mean — is the same.

A composed tree or a sum of delays keeps the exact phase type of its parts
instead of being fitted as one delay, unless `phases` is set.

What the canonical form does cost is memory. It holds an explicit `k × k`
sub-generator, where the `c² ≤ 1` fit needs `k = round(1 / c²)` phases, so a
tight (near-deterministic) delay asks for a very large dense matrix:
`Gamma(2.5e7, 2e-7)` has `c² = 4e-8`, hence 25 million phases. An
[`ErlangChain`](@ref) stores the same chain as a phase *count* and does not
grow with `k` at all. `max_phases` caps the fit so that case raises an
actionable error rather than exhausting memory; raise it if a long chain is
genuinely wanted.

# Arguments

  - `dist`: the `Distribution` to lower.
  - `PhaseType`: the [`PhaseType`](@ref) type itself, selecting the canonical
    form.

# Keyword Arguments

  - `phases`: fix the Erlang phase count instead of deriving it from the
    distribution's dispersion. With `phases = k` the result is always a
    `k`-stage Erlang whose rate matches `mean(dist)` (`rate = k / mean`), so the
    phase count — and hence the `(α, S)` dimension — is **independent of the
    distribution's value**. This is the AD-stable path for fitting under
    Turing: the number of compartments is a discrete quantity you cannot
    differentiate through, so fix it and infer only the (continuous) rate; the
    result then differentiates on every backend, Enzyme included. The default
    (`nothing`) keeps the adaptive two-moment fit, whose phase count
    `round(1 / c²)` *does* depend on the value and so steps discontinuously as
    a parameter crosses a rounding boundary. When set, `phases` overrides
    `max_phases`.
  - `max_phases`: the largest Erlang phase count to build a sub-generator for
    (default `1_000`, a `1_000 × 1_000` matrix). Only the `c² ≤ 1` branch can
    reach it; the `c² > 1` hyperexponential fit is always two phases. Ignored
    when `phases` is set. The same limit holds for each step of a tree, and
    for an `ErlangChain` turned into a `PhaseType` or a `CTMC`.

# Examples

```jldoctest
using LoweredDistributions, Distributions

lower(Gamma(3.0, 1.5), PhaseType)     # PhaseType(3 phases), was an ErlangChain
lower(Gamma(0.5, 1.0), PhaseType)     # PhaseType(2 phases), c² = 2 > 1
lower(Gamma(3.0, 1.5), PhaseType; phases = 5)   # a fixed 5-phase Erlang
lower(Exponential(2.0), PhaseType)    # PhaseType(1 phase), was a CTMC

# output

PhaseType(1 phases)
```

# See also

  - [`lower`](@ref): the adaptive dispatch this canonicalises.
  - [Fitting a lowered distribution under AD, stably](@ref fitting-ad-stable):
    the `phases` keyword worked through a Turing recipe, with the failure
    modes this method's `Union`-avoidance and `max_phases` guard against.
"""
function lower(m::AbstractLowering, ::Type{PhaseType}; kwargs...)
    throw(
        ArgumentError(
            "$(typeof(m)) is already an AbstractLowering; use `PhaseType(m)` " *
                "to convert it to the canonical PhaseType form."
        )
    )
end

function lower(
        d, ::Type{PhaseType};
        phases::Union{Nothing, Int} = nothing, max_phases::Int = _MAX_STAGES
    )
    if phases !== nothing
        _check_distribution_input(d, "lower(dist, PhaseType)")
        phases >= 1 || throw(
            ArgumentError(
                "phases must be a positive integer; got $phases"
            )
        )
        m = _read_mean(d, "lower(dist, PhaseType)")
        _check_not_negative(d, "lower(dist, PhaseType)")
        return _fixed_erlang_phase_type(m, phases)
    end
    m, scv = _two_moments(d, "lower(dist, PhaseType)")
    scv <= 1 && return _erlang_phase_type(m, scv, max_phases)
    return _hyperexponential_fit(m, scv)
end

@doc raw"""
    lower(dist, ::Type{CTMC})

Lower `dist` as `lower(dist)` does, and give the result as a [`CTMC`](@ref)
with its absorbing state.

# Examples

```jldoctest
using LoweredDistributions, Distributions

lower(Gamma(3.0, 1.5), CTMC).states

# output

(:phase_1, :phase_2, :phase_3, :absorbed)
```

# See also

  - [`lower`](@ref): `lower(dist)`, which picks the form.
"""
lower(x, ::Type{CTMC}) = _single_chain(lower(x))
_single_chain(l::Union{CTMC, AbstractChainTrick}) = _as_ctmc(l)
function _single_chain(l)
    throw(
        ArgumentError(
            "this lowers to a $(nameof(typeof(l))), which one CTMC cannot " *
                "hold; use `lower(x)`"
        )
    )
end

@doc raw"""
    Expectation

The lowering target for the deterministic, expected-value form of a model.
`lower(x, Expectation)` asks for that form, which is exact for a linear delay
tree and mean-field once transmission feeds back.

This package defines the type and no method for it: the package that owns `x`
adds the method, for example the ComposedDistributions extension for a composed
tree.
Asking for it where no method exists throws an `ArgumentError` that names the
type.

# See also

  - [`lower`](@ref): the verb that takes a target.
"""
struct Expectation end

@doc raw"""
    lower(x, target; kwargs...)

Lower `x` to the form named by `target`, a type such as `PhaseType` or
[`Expectation`](@ref).
This method is the generic signature other packages add targets to: a package
that owns `x` defines `lower(x::MyType, ::Type{Expectation}; kwargs...)`.
It is the fallback, so a target with no method for `x` throws an
`ArgumentError` that names both types.

# Arguments

  - `x`: the object to lower.
  - `target`: the lowering target, as a type.

# See also

  - [`lower`](@ref): `lower(x)` with no target.
"""
function lower(x, target; kwargs...)
    throw(
        ArgumentError(
            "no lowering of $(typeof(x)) to the target $(target) is " *
                "defined; load the package that adds it, or choose another " *
                "target."
        )
    )
end
