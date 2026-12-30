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

[`lower`](@ref) dispatches a `Distribution` to one of these. One without an
exact lowering is fitted by its mean and variance ([`ErlangChain`](@ref) for
`c² ≤ 1`, [`PhaseType`](@ref) for `c² > 1`). Four weak-dependency extensions turn any [`AbstractLowering`](@ref)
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

The chain starts in the first state unless `init` gives an initial
distribution over the states.

The rates that are parameters are those above zero.
`transitions` lists them instead when some of them may be zero.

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
[`lower`](@ref)).

# See also

  - [`PhaseType`](@ref): `PhaseType(::Coxian)` gives the canonical
    `(α, S)` embedding.

## `ErlangChain`

An exact or moment-matched Erlang chain: [`compartment_stages`](@ref) wrapped
as an [`AbstractChainTrick`](@ref).

# See also

  - [`compartment_stages`](@ref): builds the wrapped stage vector.
  - [`lower`](@ref): the adaptive dispatch that returns this for `c² ≤ 1`.

## `Expectation`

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

## `MatrixExponential`

    MatrixExponential(α, S, v)

The law with density proportional to `α' exp(S t) v` on `t ≥ 0`.

This is the generation time implied by a compartmental model with stages.
`S` is the sub-generator of the infected stages, `α` the initial distribution over them and `v` the per-stage infectiousness.
The density is normalised by `α' (-S)^-1 v`, the expected total infectiousness.

With a [`PiecewiseCTMC`](@ref) in place of `S`, the rates change with time and the law is `α' P(τ) v` for the product `P(τ)` of the interval transition matrices, with the same normalisation.

[`PhaseTypeDist`](@ref) is the case where `v` is the exit-rate vector `-S 1`.
A general `v` gives a law with the same evaluation but a different weighting of the stages.

The cdf is `α' expm1(S t) S^-1 v / (α' (-S)^-1 v)`.
Moments come from powers of `(-S)^-1`.
The moment generating function is `α' (-S - t I)^-1 v / (α' (-S)^-1 v)`, finite for `t` below the decay rate of the stages, and the characteristic function is the same with `-S - i t I`.
The Laplace transform `E[exp(-r T)]` is `mgf(d, -r)`.
`rand` inverts the cdf by bisection.

# Arguments

  - `α`: initial distribution over the stages; non-negative and summing to one.
  - `S`: sub-generator of the stages (see [`PhaseType`](@ref)).
  - `v`: per-stage infectiousness; non-negative with at least one positive entry reachable from `α`.

# Examples

```jldoctest
julia> using LoweredDistributions, Distributions

julia> d = MatrixExponential([1.0, 0.0], [-2.0 2.0; 0.0 -2.0], [0.0, 1.0]);

julia> mean(d) ≈ 1.0
true

julia> cdf(d, 0.0)
0.0

julia> mgf(d, 1.0) ≈ 4.0
true
```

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
  - [`lower`](@ref): the adaptive dispatch that returns this for `c² > 1`.

    PhaseType(m::CTMC)

Read a [`CTMC`](@ref) with one absorbing state as a [`PhaseType`](@ref): the law
of the time until the chain is absorbed.

The absorbing state is the one whose generator row is all zero.
The other states are the phases, `S` is the generator restricted to them, and
`α` is the chain's initial distribution over them.

A chain with no absorbing state, or with more than one, throws an
`ArgumentError`.

## `PhaseTypeDist`

A phase-type law as a `Distributions.Distribution`.

Wraps a [`PhaseType`](@ref)'s `(α, S)` so a lowering can be sampled and
evaluated directly. The density is `α' exp(S t) s`, where `s = -S 1` collects
the per-phase exit rates, and the survival is `α' exp(S t) 1`.

Returned by [`lowering_to_distribution`](@ref) whenever the lowering's law has
no named `Distributions.jl` family. A homogeneous chain comes back as a `Gamma`
and a single phase as an `Exponential` instead, since those names are exact.

# Fields

  - `pt`: the [`PhaseType`](@ref) of the delay given that the event occurs.
  - `occurrence`: the probability that the event occurs. Below one the law is
    defective: `cdf(d, Inf)` is `occurrence`, `rand` returns `missing` with the
    remaining probability, and `mean` and `var` are conditional on occurrence.

# See also

  - [`lowering_to_distribution`](@ref): the verb that returns this.

## `PiecewiseCTMC`

    PiecewiseCTMC(chain, breaks, multipliers)

A [`CTMC`](@ref) whose generator is scaled by a multiplier that is constant on each interval.

On the interval `[breaks[k - 1], breaks[k])` the generator is `multipliers[k] * Q`, with `breaks[0] = 0` and the last interval running to infinity.
This is a proportional hazard on an exponential base: the states and the topology are fixed and only the speed changes, so it is index-inhomogeneous and does not collapse to one sub-generator.

A phase-type base is not supported.
Scaling its sub-generator by a multiplier changes the time scale, which is not a proportional hazard.

The transition probability over `[0, t]` is the product of the matrix exponentials of the intervals it crosses.

# Arguments

  - `chain`: the base [`CTMC`](@ref), at multiplier one.
  - `breaks`: strictly increasing, positive break times.
  - `multipliers`: one more entry than `breaks`, each non-negative. A zero multiplier freezes the chain on that interval.

# Examples

```jldoctest
julia> using LoweredDistributions

julia> using LoweredDistributions: ctmc, absorption_probability

julia> m = PiecewiseCTMC(ctmc(:on => (:done => 1.0)), [1.0], [1.0, 2.0]);

julia> p = absorption_probability(m, :done, 1.0);

julia> p ≈ 1 - exp(-1.0)
true
```

See also [`transition_probability`](@ref) and [`absorption_probability`](@ref).

## `PiecewiseMatrixExponential`

    MatrixExponential(α, chain::PiecewiseCTMC, v)

The law with density proportional to `α' P(τ) v` on `τ ≥ 0`, where `P(τ)` is the transition matrix of the transient states of the [`PiecewiseCTMC`](@ref) `chain` over `[0, τ]`.

It is [`MatrixExponential`](@ref) for a chain whose rate multiplier changes with time, and this is the method of `MatrixExponential` that takes a chain.
The type it returns, `PiecewiseMatrixExponential`, is `public` and not exported.
On the interval `[breaks[k - 1], breaks[k])` the sub-generator is `multipliers[k] * S`, and `P(τ)` is the product of the matrix exponentials of the intervals `[0, τ]` crosses.
The density is normalised by `Z = ∫ α' P(τ) v dτ`, which is finite when the last multiplier is positive.
With equal multipliers `c` it is `MatrixExponential(α, c * S, v)`.

The time `τ` is measured from the start of the chain.
A chain that starts later in calendar time is the same chain with its breaks moved earlier by the start time.

The cdf is a sum over the intervals of `α' P(b) ∫ exp(m S u) du v`, and each integral comes with the step's transition matrix from one block-matrix exponential.
Every derivative rule is therefore the one of the matrix exponential, and the solve for `Z` is [`MatrixExponential`](@ref)'s elimination.
`rand` inverts the cdf by bisection.
The mean and variance come from the first two moments, each a sum over the intervals of `∫ (b + u)^k α' exp(m S u) v du` with the last interval in closed form.

# Arguments

  - `α`: initial distribution over the transient states; non-negative and summing to one.
  - `chain`: the [`PiecewiseCTMC`](@ref); its base chain's transient block is the sub-generator.
  - `v`: per-state weight; non-negative with at least one positive entry reachable from `α`.

# Examples

```jldoctest
julia> using LoweredDistributions, Distributions

julia> using LoweredDistributions: ctmc

julia> pw = PiecewiseCTMC(ctmc(:a => (:b => 2.0), :b => (:done => 2.0)), [1.0], [1.0, 1.0]);

julia> d = MatrixExponential([1.0, 0.0], pw, [0.0, 1.0]);

julia> cdf(d, 1.0) ≈ cdf(Gamma(2.0, 0.5), 1.0)
true
```

See also [`MatrixExponential`](@ref).

## `absorption_probability`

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

## `compartment_stages`

Lower a delay distribution to its compartment-stage structure.

An `Exponential(θ)` leaf gives one stage at rate ``1/\theta``; an `Erlang(k,
θ)` leaf (an integer-shape `Gamma`) gives `k` stages at rate ``1/\theta``.
Exact only for Exponential / Erlang leaves; any other family throws unless
`moment_match = true`, which lowers to the nearest Erlang chain by matching the
mean and squared coefficient of variation `c² = var / mean²` (`stages =
round(1 / c²)`, `rate = stages / mean`). An over-dispersed delay (`c² > 1`)
still throws — see [`lower`](@ref) for that case.

# Arguments

  - `d`: an Exp/Erlang delay leaf to lower.

# Keyword Arguments

  - `name`: the [`ChainStage`](@ref) name (default `:delay`).
  - `moment_match`: lower a non-Erlang leaf to the nearest Erlang chain
    instead of throwing (default `false`).

# Examples

```jldoctest
using LoweredDistributions, Distributions
using LoweredDistributions: compartment_stages

compartment_stages(Gamma(3.0, 1.5))

# output

1-element Vector{ChainStage{Float64}}:
 ChainStage(delay: 3 stages @ rate 0.6667)
```

# See also

  - [`ChainStage`](@ref): the per-stage record.
  - [`ErlangChain`](@ref): wraps the returned vector as an
    [`AbstractChainTrick`](@ref).
  - [`lower`](@ref): the adaptive fit that also covers `c² > 1`.

## `ctmc`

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

## `final_size`

    final_size(n, β, infectious_period::Exponential)

The distribution of the total number infected in a household of `n` people that starts with one infectious case.

The within-household epidemic is a Markov chain on `(susceptible, infectious)` counts.
Each susceptible is infected by each infectious person at rate `β`, and each infectious person recovers at rate `1 / mean(infectious_period)`.
The probability of each final size is summed over the order of infections and recoveries.

Returns a `DiscreteNonParametric` on `1:n`: the index case counts, so the support starts at one.

# Arguments

  - `n`: the household size, a positive integer.
  - `β`: the per-pair infection rate, non-negative.
  - `infectious_period`: an `Exponential`; a general period needs extra stages and is not supported.

# Examples

```jldoctest
julia> using LoweredDistributions, Distributions

julia> using LoweredDistributions: final_size

julia> fs = final_size(3, 0.0, Exponential(2.0));

julia> pdf(fs, 1)
1.0
```

# See also

  - [`ctmc`](@ref) and [`absorption_probability`](@ref): the same epidemic as a chain, for a question this does not answer.

## `initial_distribution`

    initial_distribution(m::AbstractLowering)

The probability of starting in each transient state of `m`, in the order of [`subgenerator`](@ref).

For a [`CTMC`](@ref) with an initial distribution that puts mass on an absorbing state, the entries sum to less than one.

# Examples

```jldoctest
julia> using LoweredDistributions, Distributions

julia> using LoweredDistributions: initial_distribution

julia> initial_distribution(lower(Gamma(2.0, 0.5)))
2-element Vector{Float64}:
 1.0
 0.0
```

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
a genuine mixture `α` (e.g. from [`lower`](@ref)'s hyperexponential fit)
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
    `α` (e.g. from [`lower`](@ref)'s hyperexponential fit) has no single
    deterministic starting state, so it needs an explicit `u0` here — see
    "Distributional interpretation" above for what that `u0` does and does
    not guarantee.

# Examples

```jldoctest
using LoweredDistributions, JumpProcesses
using LoweredDistributions: ctmc, jump_problem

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

## `linear_chain_rates`

    linear_chain_rates(delay, from, to)
    linear_chain_rates(delay, to)

The values that `delay` gives to the `rates` of [`linear_chain_reactions`](@ref), in the same order.

Use it to fit a delay inside a larger model.
Build the network once, then set its rates from each new delay.
The new delay must have the same stages as the one the network was built from.

It does not need Catalyst.jl.

# Arguments

  - `delay`: a distribution, or its lowering from [`lower`](@ref).
  - `from`, `to`: as given to `linear_chain_reactions`.
    Only whether `from` is given matters here.

# Examples

```jldoctest
using LoweredDistributions, Distributions, Catalyst
using LoweredDistributions: linear_chain_rates, linear_chain_reactions

t = Catalyst.default_t()
@species I(t) R(t)
built = linear_chain_reactions(Gamma(3.0, 1.0), I, R)
string.(built.rates) .=> linear_chain_rates(Gamma(3.0, 2.0), I, R)

# output

3-element Vector{Pair{String, Float64}}:
 "I_to_R_rate1" => 0.5
 "I_to_R_rate2" => 0.5
 "I_to_R_rate3" => 0.5
```

# See also

  - [`with_parameters`](@ref): new rates for the lowered delay itself.

## `linear_chain_reactions`

    linear_chain_reactions(delay, from, to; prefix = nothing)
    linear_chain_reactions(delay, to; prefix = nothing)

Build the Catalyst species and reactions that move individuals from `from` to
`to` after a time that follows `delay`.

Each reaction's rate is a parameter of the network, with the delay's rate as its default.
A model can then be fitted without building the network again: [`linear_chain_rates`](@ref) gives the values for another delay with the same stages.

`from` is the first stage of the delay.
An individual that enters `from` reaches `to` after a time drawn from the
lowered delay, with one new species for each further stage.

A delay more variable than an exponential starts in either of two stages.
It is rebuilt as an equivalent chain that starts in one.
Any other delay that starts in several stages throws an `ArgumentError`; use the
form without `from`, which returns every stage as a new species, and split
arrivals between them with [`initial_distribution`](@ref).

Only defined when Catalyst.jl is loaded (`using Catalyst`).

# Arguments

  - `delay`: a distribution, or its lowering from [`lower`](@ref).
  - `from`, `to`: the Catalyst species before and after the delay.

# Keyword Arguments

  - `prefix`: a `Symbol` that starts the names of the new species and rates, which are then numbered (default `nothing`).
    With `nothing` the names hold the species that the delay joins, such as `I_to_R_stage2` and `I_to_R_rate1`.
    The stages of a [`CTMC`](@ref) then keep the names of its states, and `lower(tree, CTMC)` names each after its step.
    Two delays between the same two species, or two copies of a `CTMC`, each need their own prefix.
    Catalyst joins two species or two parameters of the same name with no error.

# Returns

A named tuple of `species`, the stages with `from` first, `reactions`, and `rates`, the parameters.

# Examples

```jldoctest
using LoweredDistributions, Distributions, Catalyst
using LoweredDistributions: linear_chain_reactions

t = Catalyst.default_t()
@species I(t) R(t)
built = linear_chain_reactions(Gamma(3.0, 1.5), I, R; prefix = :I)
string.(built.species)

# output

3-element Vector{String}:
 "I(t)"
 "I2(t)"
 "I3(t)"
```

# See also

  - [`reaction_system`](@ref): the same reactions as a `ReactionSystem`.
  - [`linear_chain_rates`](@ref): the values of `rates` for another delay.

## `lower`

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
A lowering whose event may not happen has no such projection, and is an error.

The one-argument form reads a chain whose event may not happen as the delay given that it does, with the chance that it does.
When there are several ways to the event and one has a chance of exactly zero, the slope in that chance is finite but not exact.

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

julia> using LoweredDistributions: lowering_to_distribution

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

## `next_generation_matrices`

    next_generation_matrices(rs, infected, values)

Split the reaction network `rs` into the new-infection matrix `F` and the transition matrix `V` of the infected species, at a disease-free state.

The infected species follow `dx/dt = (F - V) x` near that state.
`F` holds the rates at which new infections appear, and `V` is the transfer of infected individuals between the infected species and out of them.
The reproduction number is the spectral radius of `F V^-1`.
For a lowered delay with sub-generator `S`, `V` is `-transpose(S)`, so the same `V` also builds the [`MatrixExponential`](@ref) generation time of the model.

A reaction is a *new infection* when it consumes a species that is not infected and makes an infected species.
Its positive change to the infected species goes to `F`.
Every other flow, including the infected species a new-infection reaction consumes, goes to `V`.

Only defined when Catalyst.jl is loaded (`using Catalyst`); the method lives in the `LoweredDistributionsCatalystExt` package extension.

# Arguments

  - `rs`: a Catalyst `ReactionSystem`.
  - `infected`: a vector of the infected species, in the order of the rows and columns of `F` and `V`.
  - `values`: a `Dict` giving a number for every parameter with no default and every species that is not infected, such as the disease-free population.
    The infected species are set to zero.
    A parameter with a default, such as the rate of a lowered delay, can be left out.
    When a rate changes over time, it also gives the time, as `t => 2.0`, and the matrices are those of the rates at that time.

# Returns

A named tuple `(F, V)` of `Matrix{Float64}`.

# Examples

```jldoctest
using LoweredDistributions, Catalyst
using LoweredDistributions: next_generation_matrices

rs = @reaction_network begin
    beta, S + I --> E + I
    sigma, E --> I
    gamma, I --> R
end
S, I, E, R = Catalyst.species(rs)
beta, sigma, gamma = Catalyst.parameters(rs)
values = Dict(S => 1.0, R => 0.0, beta => 0.5, sigma => 0.2, gamma => 0.25)
m = next_generation_matrices(rs, [E, I], values)
(m.F, m.V)

# output

([0.0 0.5; 0.0 0.0], [0.2 0.0; -0.2 0.25])
```

# See also

  - [`MatrixExponential`](@ref): the generation-time law whose normaliser is the reproduction number.
  - [`reaction_system`](@ref): builds the reactions of a lowered delay.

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
For a lowered `branching` process from ComposedDistributions `u` is the
expected number in each state, which grows as individuals start new ones.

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
using LoweredDistributions: ctmc, ode_problem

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
using LoweredDistributions: petri_net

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

## `reaction_system`

    reaction_system(delay, from, to; prefix = nothing, name = :lowered)

Build a Catalyst `ReactionSystem` that moves individuals from `from` to `to`
after a time that follows `delay`.

It holds the reactions of [`linear_chain_reactions`](@ref), which describes how `from` and the rates are used.

Only defined when Catalyst.jl is loaded (`using Catalyst`).

# Arguments

  - `delay`: a distribution, or its lowering from [`lower`](@ref).
  - `from`, `to`: the Catalyst species before and after the delay.

# Keyword Arguments

  - `prefix`: a `Symbol` that starts the names of the new species and rates, as for `linear_chain_reactions` (default `nothing`).
  - `name`: the `ReactionSystem`'s name (default `:lowered`).

# Examples

```jldoctest
using LoweredDistributions, Distributions, Catalyst
using LoweredDistributions: reaction_system

t = Catalyst.default_t()
@species I(t) R(t)
rs = reaction_system(Gamma(3.0, 1.5), I, R; name = :chain)
length(Catalyst.reactions(rs))

# output

3
```

# See also

  - [`linear_chain_reactions`](@ref): the species and reactions on their own, to
    add to a larger model.

## `state_index`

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

## `state_steps`

    state_steps(d)

The named steps that each state of `lower(d)` before the end is in.

The result has a tuple for each row of `subgenerator(lower(d))`, in the same order, with the outermost step first.
`lower(d, CTMC)` has the same states in the same order.
Use it to pick the states of a step, as `:ill in steps`.
The names of the states are not safe for that: both `ill` and `ill_late` have states that start with `ill_`.

A step is the wait until the event it is named after, so `:infectious` in `sequential(:infectious => latent, :recovered => stay)` is the time before a person is infectious.
`during(:infectious)` of ComposedDistributions is the time after it, which here is the step `:recovered`.

For a tree of ComposedDistributions:

  - a state of a step within a step is in both;
  - a state of a parallel tree is in the steps that its branches are at, without the branches that are over;
  - a state of a race is in the step of every cause that can still win.

A state of a delay with no named steps gives an empty tuple.

# Arguments

  - `d`: a distribution, or a tree of ComposedDistributions.

# Examples

```jldoctest
using LoweredDistributions, ComposedDistributions, Distributions
using LoweredDistributions: state_steps

tree = sequential(
    :ill => Gamma(2.0, 1.0),
    :care => sequential(
        :triage => Exponential(1.0), :ward => Exponential(5.0)
    )
)
state_steps(tree)

# output

4-element Vector{Tuple{Vararg{Symbol}}}:
 (:ill,)
 (:ill,)
 (:care, :triage)
 (:care, :ward)
```

See also [`subgenerator`](@ref).

## `subgenerator`

    subgenerator(m::AbstractLowering)

The generator of `m` restricted to its transient states.

For a [`PhaseType`](@ref), [`Coxian`](@ref) or [`ErlangChain`](@ref) this is the sub-generator `S`.
For a [`CTMC`](@ref) it is `Q` without the rows and columns of the absorbing states, in the order the states were given.
Its negative is the transition matrix of the infected compartments in a next-generation matrix.

# Examples

```jldoctest
julia> using LoweredDistributions, Distributions

julia> using LoweredDistributions: subgenerator

julia> subgenerator(lower(Gamma(2.0, 0.5)))
2×2 Matrix{Float64}:
 -2.0   2.0
  0.0  -2.0
```

See also [`initial_distribution`](@ref).

## `transition_probability`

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

## `with_parameters`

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
