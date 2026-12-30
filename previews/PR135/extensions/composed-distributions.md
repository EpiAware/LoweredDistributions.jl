# ComposedDistributions extension

`LoweredDistributionsComposedDistributionsExt` is loaded automatically when ComposedDistributions is available alongside LoweredDistributions.

## Scope

The extension lowers a composed tree of delays to one lowering for the whole tree. It also adds `flat_dimension` and `reconstruct` for lowered objects. A lowering can then be fitted through the same flat parameter vector as a composed tree.

## Public API

The extension's docstrings render here.

LoweredDistributionsComposedDistributionsExt.LoweredDistributionsComposedDistributionsExt

```julia
LoweredDistributionsComposedDistributionsExt
```

Lower a composed distribution to a backend-agnostic dynamical-systems representation (a `LoweredDistributions.AbstractLowering`), so `lower(compose(...))` yields a phase-type or continuous-time Markov chain for the whole composed delay structure that a downstream Catalyst / ODE / Petri / Jump backend can consume.

Hosted here rather than in ComposedDistributions itself: the Spec/generator knowledge the composer methods of `lower` need is LoweredDistributions' domain, so this extension reads ComposedDistributions' public composer types and reports back through `lower` rather than the other way round. Composition of phase-types is closed under the algebra, so the scalar composers lower exactly:
- `lower(::Sequential)` convolves the step lowerings into one series phase-type (the steps run back to back, so phase `i`'s exit feeds phase `i + 1`).

- `lower(::Resolve)` mixes the outcome lowerings into a hyper-phase-type weighted by the branch probabilities (cause and timing independent).

- `lower(::Compete)` races the cause-specific lowerings through a competing-risks generator (the Kronecker sum, so absorption is the first exit, i.e. the minimum). A cause that is a chain races with its first step.

- `lower(::Shared)` is transparent: a tie is a parameter-sharing annotation with no effect on the dynamics, so it lowers its wrapped leaf.

The two vector-valued composers have no single scalar time to absorption, so they lower to a `CTMC` over a joint state space rather than a phase-type:
- `lower(::Parallel)` runs the branches jointly and independently, so its generator is the Kronecker sum of the branch generators over the product state space.

- `lower(::Choose)` activates exactly one alternative, chosen externally by the selector, so its generator is the block-diagonal union of the alternative generators.

A `Parallel` or `Choose` has several times and not one, so nothing can follow it in a chain and it cannot be a cause in a race; both are errors. It can be the last step of a chain, an outcome of a `Resolve`, or a branch of another `Parallel`, each lowered to a `CTMC`.

A `branching` process lowers to the chain of one individual and the mean rate at which it starts others.

LoweredDistributions.lower

```julia
lower(b::Branching)
```

Lower a branching process to the ODE of its expected number of individuals and events over time, which `ode_problem` builds.

Each delay must lower to a chain of stages. A state of the result holds an expected number:
- `birth` counts the births so far, without the ancestors, and any other outcome of the child is counted under its own name;

- `child_<phase>` holds the potential children still to be resolved, and `child_noevent` those that never will be;

- the course has the states that `lower(course, CTMC)` names, or `course_<j>` and `course` when it is a single delay;

- `seeds` counts the ancestors, when they arrive with a gap law.

Otherwise the ancestors are there at time 0, one of them or as many as `seeds` has zeros. Ancestors at later times are an error, as is a child or a course that reads its parent's course, since the rate of a birth then depends on more than the stage an individual is in.

**Examples**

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

LoweredDistributions.lower

```julia
lower(d::Choose)
```

Lower a selector switch to the block-diagonal continuous-time Markov chain that unions the alternative generators. Exactly one alternative is active, chosen externally by the selector, so the alternatives share no transitions. The chain starts in the first alternative. To start in another, lower that alternative on its own.

LoweredDistributions.lower

```julia
lower(d::Compete, ::Type{CTMC})
```

Lower a race between causes to a `CTMC` with one absorbing state per cause.

The transient states are the joint phases of all the causes, and the first cause to exit decides which absorbing state the chain ends in. Absorbing states are named after the causes. A cause that is a chain races with its first step, and the phases of its other steps, `cause_1` and so on, follow when it wins. A cause that may not happen can wait for good, and when every cause may, the chance that all do is held in a `:noevent` state.

LoweredDistributions.lower

```julia
lower(d::Compete)
```

Lower a racing-hazard one_of node to the competing-risks phase-type. The generator is the Kronecker sum of the cause-specific lowerings, so absorption is the first exit (the minimum of the racing delays). A cause that is a chain races with its first step, and its other steps follow when it wins. For a race between whole chains, make each cause one delay with `convolved`.

LoweredDistributions.lower

```julia
lower(d::Parallel)
```

Lower independent branches to the joint continuous-time Markov chain whose generator is the Kronecker sum of the branch generators over the product state space. The branches evolve independently, each reaching its own absorbing state. The chain starts from the product of the branches' initial distributions.

A joint state is a state of each branch, joined by `__`. A branch of one delay has the states `name_1`, `name_2` and so on, and is over in `name`. Any other branch has the states of `lower(branch, CTMC)`, each after the branch's name, so its outcomes stay apart.

**Examples**

```julia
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

LoweredDistributions.lower

```julia
lower(d::Resolve, ::Type{CTMC})
```

Lower a fixed-probability outcome node to a `CTMC` with one absorbing state per outcome.

The chain starts in outcome `k`'s phases with probability `branch_probs[k]`, and ends in the absorbing state named after that outcome. A no-event outcome starts, and stays, in an absorbing state named `:noevent`, as a thinned delay does. With an outcome that is a parallel or selector node, each outcome keeps its own states as a branch of `lower(parallel(...))` does.

LoweredDistributions.lower

```julia
lower(d::Resolve)
```

Lower a fixed-probability one_of node to the hyper-phase-type that mixes the outcome lowerings, weighting each outcome's initial distribution by its branch probability.

With a no-event branch the result is a `CTMC` with a `:noevent` state, as for a thinned delay.

LoweredDistributions.lower

```julia
lower(d::Sequential, ::Type{CTMC})
```

Lower a chain of steps to a `CTMC` whose states are named after the steps.

Phase `j` of step `name` is the state `name_j`, so the time to an event is the time to leave its step's phases. The last step keeps its own outcomes: a chain that ends in a race or a split ends in one absorbing state per outcome, named after it, as `lower(outcome, CTMC)` gives. A last step with one outcome ends in an absorbing state named after the step. A step may not happen, as after `thin`. Those for whom it does not go through the steps before it, and then to a `:noevent` state.

LoweredDistributions.lower

```julia
lower(d::Sequential)
```

Lower a chain of steps to the series phase-type that convolves the step lowerings. Phase `i`'s exit feeds the start of phase `i + 1`, so the absorbing time is the sum of the step delays.

LoweredDistributions.lower

```julia
lower(d::Shared)
```

Lower a shared-parameter leaf by lowering its wrapped distribution. The tie is a parameter-sharing annotation with no effect on the dynamics.

LoweredDistributions.lower

```julia
lower(d::Uncertain)
```

Refuse to lower a leaf whose parameters are distributions.

Lowering would use the template's parameter values and ignore the distributions, which is the wrong model. Give the parameters values with `update(tree, params)` and lower the result.

LoweredDistributions.lower

```julia
lower(d::Varying)
```

Refuse to lower a leaf that depends on a covariate context.

Instantiate the leaf at a context with `instantiate` and lower the result.

LoweredDistributions.lower

```julia
lower(d::Union{TruncatedTree, TruncatedBranching})
```

Refuse to lower a truncated tree.

Truncation is about which individuals have been seen by a given time, which is no part of how an individual moves through the stages. Lower the tree inside it.
