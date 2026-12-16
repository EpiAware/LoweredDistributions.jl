# LoweredDistributions

_A distribution-lowering hub: `lower` maps a `Distributions.Distribution` onto a backend-agnostic dynamical-systems representation._

## Why LoweredDistributions?
- A delay distribution and a compartmental model are two views of the same thing, and `lower` gives you the compartmental view without hand-deriving the generator.

- Exact phase-type matches are used where they exist (Erlang chains, two-state continuous-time Markov chains, Coxian and general phase-type), with moment-matching as a documented fallback.

- Every lowering converges on one canonical `PhaseType(α, S)` shape, so a new backend only has to consume that single interface.

- Four backend extensions (Catalyst, SciMLBase, JumpProcesses, AlgebraicPetri) share the same lowering, so switching backend does not mean re-deriving the dynamical system.

- A composed chain (ComposedDistributions.jl) or a convolved series (ConvolvedDistributions.jl) lowers as a whole, so a multi-step delay collapses to one dynamical system.

- Lowering is exact where the maths allows it and explicit about the rest, so a shape with no meaningful lowering raises a clear error.

See the [lowering tutorial](/tutorials/lowering-backends#lowering-backends) for the full hierarchy, the fitting criterion, and a worked example across all four backends.

## Getting started

A delay from onset to discharge is often several steps in series. Here an `Erlang`-shaped admission delay is followed by an exponential stay. Loading ComposedDistributions.jl lets `lower` take the whole composed tree at once.

```julia
using LoweredDistributions, Distributions, ComposedDistributions

delay = sequential(Gamma(3.0, 1.5), Exponential(2.0))
lower(delay)
```

```ansi
PhaseType(4 phases)
```

The result is one phase-type for the whole chain: four compartments, three for the `Gamma` step and one for the `Exponential` step. Every phase-type lowering converts to the canonical `PhaseType(α, S)` view, the sub-generator shape the backends consume.

```julia
PhaseType(lower(delay)).S
```

```ansi
4×4 Matrix{Float64}:
 -0.666667   0.666667   0.0       -0.0
  0.0       -0.666667   0.666667  -0.0
  0.0        0.0       -0.666667   0.666667
  0.0        0.0        0.0       -0.5
```

A single delay lowers the same way. A `Gamma(3, 1.5)` is exactly three exponential compartments in series, each left at rate `1/1.5`, so it lowers to an `ErlangChain`.

```julia
lower(Gamma(3.0, 1.5))
```

```ansi
ErlangChain(3 compartments)
```

Some leaves have no single lowering and are refused with an `ArgumentError`. These include `Truncated` distributions and the deferred leaves `uncertain` and `varying` from ComposedDistributions.jl.

The [tutorial](/tutorials/lowering-backends#lowering-backends) takes one delay through all four backends and checks each against the distribution it came from. See the [documentation](https://lowereddistributions.epiaware.org/dev/) for the full walkthrough.

## Related packages
- [ComposedDistributions.jl](https://composeddistributions.epiaware.org/dev/) composes distributions into event-tree chains; loading it alongside this package lowers a whole `Sequential`/`Resolve`/`Compete`/`Parallel`/`Choose` chain to one dynamical system, not leaf by leaf.

- [ConvolvedDistributions.jl](https://convolveddistributions.epiaware.org/dev/) sums independent delays; a lowering extension here lets a convolved series lower as a whole too.

- [ModifiedDistributions.jl](https://modifieddistributions.epiaware.org/dev/) wraps a distribution with one behaviour change at a time. The modifiers that carry dynamics lower: an `affine` rescale, a hazard `modify` (a piecewise one to a `PiecewiseCTMC`) on an `Exponential`, and `thin`. The observation-only ones (a shift, a `weight`, a forward transform) are refused rather than silently approximated.

- [CensoredDistributions.jl](https://censoreddistributions.epiaware.org/stable/) adds primary-event and interval censoring on top of a delay distribution, upstream of any lowering.

- [DistributionsInference.jl](https://github.com/EpiAware/DistributionsInference.jl) is the emerging home for probabilistic-programming integrations across the EpiAware distribution packages.

## Where to learn more
- Want to get started running code? See the [tutorials](/tutorials/index#getting-started).

- Want to understand the API? See the [API reference](https://lowereddistributions.epiaware.org/dev/lib/public).

- Want to see the code? Check out our [GitHub repository](https://github.com/EpiAware/LoweredDistributions.jl).

## Getting help

For usage questions, ask on the [Julia Discourse](https://discourse.julialang.org) (the SciML or usage categories) or the [epinowcast community forum](https://community.epinowcast.org), our home for epidemiological modelling questions. Please use [GitHub issues](https://github.com/EpiAware/LoweredDistributions.jl/issues) for bug reports and feature requests only.

## Contributing

We welcome contributions and new contributors! Please open an issue or pull request on [GitHub](https://github.com/EpiAware/LoweredDistributions.jl). This package follows [ColPrac](https://github.com/SciML/ColPrac) and is formatted with [Runic](https://github.com/fredrikekre/Runic.jl).

## How to cite

If you use LoweredDistributions in your work, please cite it. Citation metadata lives in [`CITATION.cff`](https://github.com/EpiAware/LoweredDistributions.jl/blob/main/CITATION.cff), which GitHub renders as a "Cite this repository" button on the repository page.

## Code of conduct

Please note that the LoweredDistributions project is released with a [Contributor Code of Conduct](https://github.com/EpiAware/.github/blob/main/CODE_OF_CONDUCT.md). By contributing, you agree to abide by its terms.
