# Public API — LoweredDistributions.jl

    LoweredDistributions

A distribution-lowering hub: [`lower`](@ref) maps a `Distributions`
`Distribution` onto a backend-agnostic dynamical-systems representation, an
[`AbstractLowering`](@ref).

Two branches populate the hierarchy:

  - the phase-type branch, [`AbstractChainTrick`](@ref) — [`ErlangChain`](@ref),
    [`Coxian`](@ref), and [`PhaseType`](@ref), all built from a finite
    absorbing Markov chain over exponential phases, and all convertible to the
    canonical `PhaseType(α, S)` view;
  - the memoryless generator, [`CTMC`](@ref), built with [`ctmc`](@ref).

[`lower`](@ref) dispatches a `Distribution` to one of these; [`phase_type`](@ref)
is the adaptive two-moment fit ([`ErlangChain`](@ref) for `c² ≤ 1`,
[`PhaseType`](@ref) for `c² > 1`) `lower` uses for anything without an exact
lowering. Four weak-dependency extensions turn any [`AbstractLowering`](@ref)
into a backend object: Catalyst.jl (reaction-network `Reaction`s via
[`linear_chain_reactions`](@ref), or a full `ReactionSystem` via
[`reaction_system`](@ref)), SciMLBase.jl (the linear forward-Kolmogorov
`ODEProblem` via [`ode_problem`](@ref)), AlgebraicPetri.jl
(a `LabelledPetriNet` via [`petri_net`](@ref)), and JumpProcesses.jl
(an exact-simulation `JumpProblem` via [`jump_problem`](@ref)).

# Examples

```jldoctest
using LoweredDistributions, Distributions

lower(Exponential(2.0))
lower(Gamma(3.0, 1.5))

# output

ErlangChain(3 compartments)
```

## `AbstractChainTrick`

Phase-type branch of [`AbstractLowering`](@ref).

Representations built from a finite absorbing Markov chain over exponential
phases: [`ErlangChain`](@ref), [`Coxian`](@ref), and [`PhaseType`](@ref). Every
concrete subtype converts to the canonical `PhaseType(α, S)` view (see
`PhaseType(::AbstractChainTrick)` methods), which is what a downstream backend
(e.g. the Catalyst extension) consumes.

## `AbstractLowering`

Root of the distribution-lowering hierarchy.

A backend-agnostic dynamical-systems representation that [`lower`](@ref)
produces from a `Distributions.Distribution`. [`CTMC`](@ref) subtypes this
directly; the phase-type representations subtype it through
[`AbstractChainTrick`](@ref).

## `CTMC`

A continuous-time Markov chain generator over states.

`CTMC` holds a transition-intensity (generator) matrix `Q` over an ordered set
of `states`. Off-diagonal `Q[i, j]` is the `i -> j` transition rate, and each
diagonal is `Q[i, i] = -sum_{j != i} Q[i, j]`. Holding times are exponential,
so the transition-probability matrix is `P(t) = exp(Q t)` in closed form (see
[`transition_probability`](@ref)).

Build it with [`ctmc`](@ref).

# See also

  - [`ctmc`](@ref): the constructor verb.
  - [`transition_probability`](@ref): the `exp(Q t)` kernel.

## `ChainStage`

A single Erlang stage of a linear-chain delay representation.

An Erlang(``k``, ``\theta``) delay is `stages = k` Exponential sub-compartments
in series, each leaving at `rate = 1/\theta`. An Exponential(``\theta``) delay
is the `stages = 1` case. The mean dwell time is `stages / rate`; `name` records
which step of a chain the stage came from (`:delay` for a single leaf).

# See also

  - [`compartment_stages`](@ref): builds these from a delay.
  - [`ErlangChain`](@ref): the [`AbstractChainTrick`](@ref) wrapping a vector of
    these.

## `Coxian`

A Coxian phase-type: `stages` exponential phases visited in order, each
absorbing with probability `1 - probs[i]` instead of continuing to phase `i +
1` (`probs[end]` is ignored — the last phase always absorbs on exit).

A sequential (never-branching) chain like this can only reach a squared
coefficient of variation `c² ≤ 1` (the same regime as [`ErlangChain`](@ref),
which it generalises to heterogeneous per-phase rates); an over-dispersed `c² >
1` delay needs the branching a general [`PhaseType`](@ref) allows (see
[`phase_type`](@ref)).

# See also

  - [`PhaseType`](@ref): `PhaseType(::Coxian)` gives the canonical
    `(α, S)` embedding.

## `ErlangChain`

An exact or moment-matched Erlang chain: [`compartment_stages`](@ref) wrapped
as an [`AbstractChainTrick`](@ref).

# See also

  - [`compartment_stages`](@ref): builds the wrapped stage vector.
  - [`phase_type`](@ref): the adaptive fit that returns this for `c² ≤ 1`.

## `PhaseType`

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
  - [`phase_type`](@ref): the adaptive fit that returns this for `c² > 1`.

    PhaseType(m::CTMC)

Read an absorbing [`CTMC`](@ref) as a canonical [`PhaseType`](@ref).

The absorbing state is the one whose generator row is all zero. The remaining
states are the transient phases, `S` is the generator restricted to them, and
`α` starts in the first transient state — the convention `lower(::Exponential)`
already follows.

A chain with no absorbing state, or with more than one, has no scalar time to
absorption. That is the shape `lower(::Parallel)` and `lower(::Choose)` produce,
and it throws here rather than returning a meaningless law.

## `PhaseTypeDist`

A phase-type law as a `Distributions.Distribution`.

Wraps a [`PhaseType`](@ref)'s `(α, S)` so a lowering can be sampled and
evaluated directly. The density is `α' exp(S t) s`, where `s = -S 1` collects
the per-phase exit rates, and the survival is `α' exp(S t) 1`.

Returned by [`lowering_to_distribution`](@ref) whenever the lowering's law has
no named `Distributions.jl` family. A homogeneous chain comes back as a `Gamma`
and a single phase as an `Exponential` instead, since those names are exact.

# Fields

  - `pt`: the [`PhaseType`](@ref) whose law this is.

# See also

  - [`lowering_to_distribution`](@ref): the verb that returns this.

## `compartment_stages`

Lower a delay distribution to its compartment-stage structure.

An `Exponential(θ)` leaf gives one stage at rate ``1/\theta``; an `Erlang(k,
θ)` leaf (an integer-shape `Gamma`) gives `k` stages at rate ``1/\theta``.
Exact only for Exponential / Erlang leaves; any other family throws unless
`moment_match = true`, which lowers to the nearest Erlang chain by matching the
mean and squared coefficient of variation `c² = var / mean²` (`stages =
round(1 / c²)`, `rate = stages / mean`). An over-dispersed delay (`c² > 1`)
still throws — see [`phase_type`](@ref) for that case.

# Arguments

  - `d`: an Exp/Erlang delay leaf to lower.

# Keyword Arguments

  - `name`: the [`ChainStage`](@ref) name (default `:delay`).
  - `moment_match`: lower a non-Erlang leaf to the nearest Erlang chain
    instead of throwing (default `false`).

# Examples

```jldoctest
using LoweredDistributions, Distributions

compartment_stages(Gamma(3.0, 1.5))

# output

1-element Vector{ChainStage{Float64}}:
 ChainStage(delay: 3 stages @ rate 0.6667)
```

# See also

  - [`ChainStage`](@ref): the per-stage record.
  - [`ErlangChain`](@ref): wraps the returned vector as an
    [`AbstractChainTrick`](@ref).
  - [`phase_type`](@ref): the adaptive fit that also covers `c² > 1`.

## `ctmc`

    ctmc(specs::Pair...)

Build a [`CTMC`](@ref) from `from => (to => rate, ...)` transition-rate specs.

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

## `jump_problem`

    jump_problem(m::AbstractLowering, tspan; u0 = nothing)

Build a `JumpProcesses.JumpProblem` that exactly simulates a single
individual jumping between `m`'s states at its generator rates (a
Gillespie/Doob sample path of the underlying continuous-time Markov chain).
Solving it (e.g. with `SSAStepper()`) draws one such path over `tspan`.

Every off-diagonal generator entry `Q[i, j] > 0` becomes one
`JumpProcesses.MassActionJump` transition `state_i -> state_j` at that
constant rate, applied to a per-state population count (`u`, integers), not
the occupation-probability vector `ode_problem` and `petri_net` use.

**Distributional interpretation.** For an `m` produced by [`lower`](@ref)
started from its *default* `u0` (a single individual deterministically in the
first/entry state — every [`ErlangChain`](@ref)/[`Coxian`](@ref)/[`CTMC`](@ref)
lowering, and any [`PhaseType`](@ref) with a one-hot `α`), the chain is
guaranteed to reach the absorbing state, and the time it first does so is one
exact draw from the `Distribution` that `m` lowers. This does NOT hold for an
arbitrary `m`: a hand-built [`ctmc`](@ref) need not have an absorbing state at
all (the simulation then just runs until `tspan` ends), and a `PhaseType` with
a genuine mixture `α` (e.g. from [`phase_type`](@ref)'s hyperexponential fit)
has no single deterministic starting state to default from — an explicit `u0`
there fixes the simulation to start from that one state, giving a draw from
the distribution *conditional on that starting phase*, not from the mixture
itself. To draw an exact mixture sample, sample the starting phase from `α`
yourself (e.g. `rand(Categorical(α))`) and pass the matching one-hot `u0`.

Only defined when JumpProcesses is loaded (`using JumpProcesses`); the method
lives in the `LoweredDistributionsJumpProcessesExt` package extension.

# Arguments

  - `m`: the [`AbstractLowering`](@ref) to build the jump process for, or a
    `Distribution` that lowers to one.
  - `tspan`: the `(t0, t1)` simulation span.

# Keyword Arguments

  - `u0`: the initial per-state population counts (a `Vector{<:Integer}`).
    Defaults to a single individual in the first state, which is what every
    [`ErlangChain`](@ref)/[`Coxian`](@ref)/[`CTMC`](@ref) lowering starts
    from; a general [`PhaseType`](@ref) with a mixture initial distribution
    `α` (e.g. from [`phase_type`](@ref)'s hyperexponential fit) has no single
    deterministic starting state, so it needs an explicit `u0` here — see
    "Distributional interpretation" above for what that `u0` does and does
    not guarantee.

# Examples

```jldoctest
using LoweredDistributions, JumpProcesses

model = ctmc(:well => (:ill => 0.2), :ill => (:well => 0.3, :dead => 0.1))
prob = jump_problem(model, (0.0, 5.0))
sol = solve(prob, SSAStepper())
sum(sol.u[end])

# output

1
```

# See also

  - [`lower`](@ref), [`CTMC`](@ref), [`AbstractChainTrick`](@ref): produce the
    `m` this reads.
  - [`ode_problem`](@ref), [`petri_net`](@ref): the SciMLBase and
    AlgebraicPetri alternatives for the same lowering.

## `linear_chain_reactions`

    linear_chain_reactions(chain::AbstractChainTrick, from, to; prefix = :stage)
    linear_chain_reactions(dist::Distribution, from, to; kwargs...)

Build the Catalyst reactions threading `from`, through one species per phase of
`chain` (or `lower(dist)`), to `to`.

Only defined when Catalyst.jl is loaded (`using Catalyst`); the methods live in
the `LoweredDistributionsCatalystExt` package extension.

The `Distribution` form needs `lower(dist) isa AbstractChainTrick`; a
distribution lowering to a bare [`CTMC`](@ref) (e.g. `lower(::Exponential)`,
the degenerate two-state form) is not a `from -> to` compartment pipe and is
out of scope for this bridge — pass `ErlangChain(dist)` explicitly, or lower it
via [`phase_type`](@ref) / [`compartment_stages`](@ref) directly, for the
Exponential/Erlang case.

# Arguments

  - `chain`: the [`AbstractChainTrick`](@ref) to build reactions for, or a
    `Distribution` that lowers to one.
  - `from`, `to`: the upstream and downstream Catalyst species.

# Keyword Arguments

  - `prefix`: a `Symbol` prefixing the generated sub-compartment species names
    (default `:stage`).

# Examples

```jldoctest
using LoweredDistributions, Distributions, Catalyst

t = Catalyst.default_t()
@species From(t) To(t)
built = linear_chain_reactions(Gamma(3.0, 1.5), From, To; prefix = :I)
length(built.species)

# output

3
```

# See also

  - [`reaction_system`](@ref): wraps this into a full `ReactionSystem`.
  - [`lower`](@ref), [`AbstractChainTrick`](@ref): produce the `chain` this
    reads.

## `lower`

    lower(dist::Distribution)

Lower a `Distribution` to a backend-agnostic dynamical-systems representation
(an [`AbstractLowering`](@ref)).

  - `Exponential` lowers to a two-state degenerate [`CTMC`](@ref) (`on ->
    absorbed` at the exponential's rate) — the trivial case of the CTMC fast
    path.
  - `Gamma` (including integer-shape Erlang) lowers to an [`ErlangChain`](@ref)
    when `c² = var / mean² ≤ 1` (always true for `shape ≥ 1`), and to a
    [`phase_type`](@ref) fit otherwise.
  - Any other `Distribution` lowers via the adaptive [`phase_type`](@ref) fit.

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
  - [`ctmc`](@ref), [`ErlangChain`](@ref), [`phase_type`](@ref): the
    representations this dispatches to.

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

    lower(dist::Distribution, ::Type{PhaseType}; max_phases = 1_000)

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

What the canonical form does cost is memory. It holds an explicit `k × k`
sub-generator, where the `c² ≤ 1` fit needs `k = round(1 / c²)` phases, so a
tight (near-deterministic) delay asks for a very large dense matrix:
`Normal(5, 0.001)` has `c² = 4e-8`, hence 25 million phases. An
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
    when `phases` is set.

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
  - [`phase_type`](@ref): the two-moment fit both share.
  - [Fitting a lowered distribution under AD, stably](@ref fitting-ad-stable):
    the `phases` keyword worked through a Turing recipe, with the failure
    modes this method's `Union`-avoidance and `max_phases` guard against.

## `lowering_to_distribution`

    lowering_to_distribution(l)
    lowering_to_distribution(l, ::Type{F})

Map a lowering back to a `Distributions.Distribution`.

The one-argument form returns the lowering's own law, exactly. A homogeneous
[`ErlangChain`](@ref) is a `Gamma`, a single phase an `Exponential`, and
anything else a [`PhaseTypeDist`](@ref), whose density is closed form.

The two-argument form projects onto the named family `F` by matching the first
two moments. This is the only way back to the family a delay started as:
[`lower`](@ref) keeps a delay's mean and squared coefficient of variation and
nothing else, so `lower(LogNormal(0, 0.5))` and a moment-matched `Gamma` land on
the same chain and the family cannot be read back from it.

!!! note "The round trip is not the identity"
    `lower` quantises the phase count to `k = round(1 / c²)` when `c² <= 1`, so
    the recovered variance sits on the `1 / k` grid while the mean stays exact.
    `lowering_to_distribution(lower(d), F) == d` does not hold in general.
    For a positive-support two-moment family (`Gamma`, `LogNormal`),
    `lower(lowering_to_distribution(lower(d), F))` is the same chain as
    `lower(d)` up to floating point.

# Arguments

  - `l`: the lowering to read back.
  - `F`: a distribution family to project onto. `Exponential`, `Gamma`,
    `LogNormal` and `Normal` invert their moments in closed form; another
    family throws an `ArgumentError`.

# Examples

```jldoctest
julia> using LoweredDistributions, Distributions

julia> d = lowering_to_distribution(lower(Gamma(3.0, 1.5)));

julia> d isa Gamma
true

julia> lowering_to_distribution(lower(Exponential(2.0))) isa Exponential
true

julia> lowering_to_distribution(lower(Gamma(0.5, 1.0))) isa LoweredDistributions.PhaseTypeDist
true

julia> lowering_to_distribution(lower(LogNormal(0.0, 0.5)), LogNormal) isa LogNormal
true
```

# See also

  - [`lower`](@ref): the forward direction this reads back.
  - [`PhaseTypeDist`](@ref): the return type when the law has no family name.

## `ode_problem`

    ode_problem(m::AbstractLowering, tspan; u0 = nothing)

Build the linear forward-Kolmogorov ODE `du/dt = Q' u` for `m` as a
`SciMLBase.ODEProblem`, ready to `solve` with any OrdinaryDiffEq-compatible
algorithm.

`u` is the state-occupation probability vector: one entry per state
(`m.states` order) for a `CTMC`, or one entry per transient phase plus a
trailing absorbed-mass entry for an `AbstractChainTrick` (its canonical
[`PhaseType`](@ref) view, extended with the absorbing state). `sum(u)` is
conserved at 1 for every `t`.

Only defined when SciMLBase is loaded (`using SciMLBase`, or any package that
depends on it, e.g. `using OrdinaryDiffEq`); the method lives in the
`LoweredDistributionsSciMLBaseExt` package extension.

# Arguments

  - `m`: the [`AbstractLowering`](@ref) to build the ODE for.
  - `tspan`: the `(t0, t1)` integration span.

# Keyword Arguments

  - `u0`: the initial state-occupation vector. Defaults to a point mass on the
    first state (`CTMC`) or the phase-type's own initial distribution `α`
    (`AbstractChainTrick`, absorbed mass `0`).

# Examples

```jldoctest
using LoweredDistributions, SciMLBase, OrdinaryDiffEqTsit5

model = ctmc(:well => (:ill => 0.2), :ill => (:well => 0.3, :dead => 0.1))
prob = ode_problem(model, (0.0, 5.0))
sol = solve(prob, Tsit5())
round.(sol.u[end]; digits = 3)

# output

3-element Vector{Float64}:
 0.596
 0.294
 0.11
```

# See also

  - [`lower`](@ref), [`CTMC`](@ref), [`AbstractChainTrick`](@ref): produce the
    `m` this reads.
  - [`reaction_system`](@ref): the Catalyst reaction-network alternative for
    the same lowering.

## `parameters`

The continuous parameters of a lowered object as a `NamedTuple`, its structure
held fixed. Paired with [`update`](@ref): `update(l, parameters(l)) == l`.

The keys are per lowered type:

  - [`ErlangChain`](@ref), [`Coxian`](@ref), [`CTMC`](@ref): `(; rates)` — the
    per-stage / per-phase / per-transition rates. For a `CTMC` these are the
    existing (structurally present) off-diagonal rates only, in row-major order.
  - [`PhaseType`](@ref): `(; α, S)` — the raw initial distribution and
    sub-generator entries.

# Arguments

  - `l`: the lowered object to read parameters from.

# Examples

```jldoctest
using LoweredDistributions, Distributions

e = lower(Gamma(3.0, 1.0))      # a 3-stage ErlangChain, structure fixed
p = LoweredDistributions.parameters(e)  # (; rates = [...]) — the per-stage rates
LoweredDistributions.update(e, p) == e  # the round-trip this pairs with

# output

true
```

# See also

  - [`update`](@ref): the structure-preserving rebuild this inverts.

## `petri_net`

    petri_net(m::AbstractLowering; prefix = :state)

Build an `AlgebraicPetri.LabelledPetriNet` for `m`'s full state-space
generator, plus the name-indexed rate and initial-condition `Dict`s
`AlgebraicPetri.vectorfield`'s own mass-action ODE function needs (it indexes
`u`/`p` by species/transition name, not position).

Every off-diagonal generator entry `Q[i, j] > 0` becomes one Petri net
transition `state_i -> state_j` at that constant rate. Only defined when
AlgebraicPetri.jl is loaded (`using AlgebraicPetri`); the method lives in the
`LoweredDistributionsAlgebraicPetriExt` package extension.

AlgebraicPetri's own `vectorfield` also accepts a time/state-varying
`Function` rate per transition (its mass-action kinetics is more general than
this package needs), but every `AbstractLowering`'s generator is constant in
practice — a [`PhaseType`](@ref)'s `S` is type-constrained to
`<: AbstractMatrix{<:Real}` at construction, and a [`CTMC`](@ref)'s `Q` is
runtime-validated the same way by `_validate_generator` — so a
`Function`-valued rate should never reach here. The extension asserts this
explicitly at the entry point rather than relying on either upstream
guarantee alone.

# Arguments

  - `m`: the [`AbstractLowering`](@ref) to build the Petri net for, or a
    `Distribution` that lowers to one.

# Keyword Arguments

  - `prefix`: a `Symbol` prefixing the generated state names (default
    `:state`).

# Examples

```julia
using LoweredDistributions, Distributions, AlgebraicPetri

built = petri_net(Gamma(3.0, 1.5))
f! = vectorfield(built.petri_net)
du = Dict(k => 0.0 for k in keys(built.u0))
f!(du, built.u0, built.rates, 0.0)
```

Not a live `@example`: AlgebraicPetri's own Catalyst weakdep extension caps
Catalyst at a version incompatible with this package's own Catalyst
extension, so the two cannot load in the same doctest session. This exact
sequence — default `prefix`, `vectorfield`, and the `f!` call — is exercised
by name in the isolated `test/algebraic_petri` test environment instead (see
`test/algebraic_petri/petri.jl`).

# See also

  - [`ode_problem`](@ref), [`reaction_system`](@ref): the SciMLBase and
    Catalyst alternatives for the same lowering.

## `phase_type`

Adaptively fit a phase-type representation to `d` by matching its first two
moments.

Under-dispersed or exactly-dispersed (`c² = var(d) / mean(d)² ≤ 1`) delays fit
an [`ErlangChain`](@ref) exactly on the mean (the same moment match
[`compartment_stages`](@ref) performs). Over-dispersed delays (`c² > 1`) fit a
two-phase hyperexponential [`PhaseType`](@ref) (a mixture of two Exponentials)
by the balanced-means method: with `p = (1 + sqrt((c² - 1) / (c² + 1))) / 2`,
rates `λ₁ = 2p / mean(d)` and `λ₂ = 2(1 - p) / mean(d)` give a mixture with
`p`/`1 - p` phase weights that matches `mean(d)` and `c²` exactly. A sequential
chain (an [`ErlangChain`](@ref) or [`Coxian`](@ref)) cannot reach `c² > 1` —
only a branching (mixture) structure can, hence the different representation.

# Examples

```jldoctest
using LoweredDistributions, Distributions

phase_type(Gamma(2.5, 1.0))     # c² = 0.4 ≤ 1 -> ErlangChain
phase_type(Gamma(0.5, 1.0))     # c² = 2 > 1   -> PhaseType (hyperexponential)

# output

PhaseType(2 phases)
```

# See also

  - [`ErlangChain`](@ref), [`PhaseType`](@ref): the two representations this
    returns.
  - [`lower`](@ref): dispatches here for the over-dispersed case.

## `reaction_system`

    reaction_system(chain::AbstractChainTrick, from, to; prefix = :stage, name = :lowered)
    reaction_system(dist::Distribution, from, to; kwargs...)

Build a Catalyst `ReactionSystem` for `chain` (or `lower(dist)`) between the
`from` and `to` species — [`linear_chain_reactions`](@ref) wrapped into a
complete model, ready for the Catalyst/ModelingToolkit ODE, SDE, or jump
conversion.

Only defined when Catalyst.jl is loaded (`using Catalyst`); the method lives in
the `LoweredDistributionsCatalystExt` package extension.

# Arguments

  - `chain`: the [`AbstractChainTrick`](@ref) to build the system for, or a
    `Distribution` that lowers to one (see [`linear_chain_reactions`](@ref) for
    the scope of that form).
  - `from`, `to`: the upstream and downstream Catalyst species.

# Keyword Arguments

  - `prefix`: a `Symbol` prefixing the generated sub-compartment species names
    (default `:stage`).
  - `name`: the `ReactionSystem`'s name (default `:lowered`).

# Examples

```jldoctest
using LoweredDistributions, Distributions, Catalyst

t = Catalyst.default_t()
@species From(t) To(t)
rs = reaction_system(Gamma(3.0, 1.5), From, To; name = :chain)
length(Catalyst.reactions(rs))

# output

4
```

# See also

  - [`linear_chain_reactions`](@ref): the lower-level species/reaction builder
    this wraps.

## `state_index`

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

## `transition_probability`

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

## `update`

Rebuild a lowered object with new continuous `params`, preserving its structure
(phase count, transition topology, state set). Pure — it returns a new object
of the same concrete type and never mutates `l`.

`params` is either a `NamedTuple` matching [`parameters`](@ref)'s keys for `l`'s
type, or a flat `AbstractVector` in that type's canonical order:

  - [`ErlangChain`](@ref) / [`Coxian`](@ref): the rates, in stage / phase order.
  - [`CTMC`](@ref): the existing off-diagonal transition rates, row-major
    (state `i` outer, `j` inner, skipping absent transitions). Editing an
    existing transition is a parameter change; introducing a new one is a
    structural change and needs a fresh `lower`, not `update`.
  - [`PhaseType`](@ref): `[α; vec(S)]` — the initial distribution followed by
    the column-major sub-generator entries.

The `eltype` of a flat vector flows into the rebuilt object, so a differentiated
parameter carries straight through; this is the AD-stable form for fitting. The
rebuild goes through the object's own constructor, so its validity checks (a
`PhaseType`'s `α` summing to one and `S` being a sub-generator, a `CTMC`'s rows
summing to zero) still apply — `update` enforces nothing beyond them.

# Arguments

  - `l`: the lowered object whose structure to preserve.
  - `params`: a `NamedTuple` or flat `AbstractVector` of new continuous values.

# Examples

```jldoctest
using LoweredDistributions, Distributions

e = lower(Gamma(3.0, 1.0))              # a 3-stage ErlangChain, structure fixed
e2 = LoweredDistributions.update(e, [0.5])  # same structure, new per-stage rate
LoweredDistributions.parameters(e2)     # (; rates = [0.5])

# output

(rates = [0.5],)
```

# See also

  - [`parameters`](@ref): the read-back pair, `update(l, parameters(l)) == l`.
  - [`lower`](@ref): chooses the structure `update` then holds fixed.
