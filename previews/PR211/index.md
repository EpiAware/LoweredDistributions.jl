# LoweredDistributions

Turn a delay distribution into compartments for an ODE or stochastic model.

## Why LoweredDistributions?
- Use a delay estimated from data in a compartmental model without working out the compartments by hand.

- Get exact compartments where they exist, and otherwise an approximation with the same mean.

- Turn a whole chain of delays, or a sum of delays, into compartments at once.

- Use the result as an ODE model, a reaction network, a Petri net or a stochastic simulation.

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

The [tutorial](/tutorials/lowering-backends#lowering-backends) says what each of the four backends is for. See the [documentation](https://lowereddistributions.epiaware.org/dev/) for the tutorials and the API reference.

## Related packages
- [ComposedDistributions.jl](https://composeddistributions.epiaware.org/dev/): when you want to join the delays between events, such as symptom onset, admission and death, into one model.

- [ConvolvedDistributions.jl](https://convolveddistributions.epiaware.org/stable/): when you want the total of several delays, or the difference between two, without the steps in between.

- [CensoredDistributions.jl](https://censoreddistributions.epiaware.org/stable/): when event times are only known to the day or to a range.

- [ModifiedDistributions.jl](https://modifieddistributions.epiaware.org/dev/): when you want to rescale, shift or weight a delay, or change its hazard.

- [DistributionsInference.jl](https://distributionsinference.epiaware.org/stable/): when you want to estimate the parameters of a model from data.

## Where to learn more
- Run code with the [tutorials](/tutorials/index#getting-started).

- Look up functions in the [API reference](https://lowereddistributions.epiaware.org/dev/lib/public).

- Read the code in the [GitHub repository](https://github.com/EpiAware/LoweredDistributions.jl).

## Getting help

For usage questions, ask on the [Julia Discourse](https://discourse.julialang.org) (the SciML or usage categories) or the [epinowcast community forum](https://community.epinowcast.org), our home for epidemiological modelling questions. Please use [GitHub issues](https://github.com/EpiAware/LoweredDistributions.jl/issues) for bug reports and feature requests only.

## Contributing

We welcome contributions and new contributors! Please open an issue or pull request on [GitHub](https://github.com/EpiAware/LoweredDistributions.jl). This package follows [ColPrac](https://github.com/SciML/ColPrac) and is formatted with [Runic](https://github.com/fredrikekre/Runic.jl).

## How to cite

If you use LoweredDistributions in your work, please cite it. Citation metadata lives in `CITATION.cff` in the repository root, which GitHub renders as a "Cite this repository" button on the [repository page](https://github.com/EpiAware/LoweredDistributions.jl).

## Code of conduct

Please note that the LoweredDistributions project is released with a [Contributor Code of Conduct](https://github.com/EpiAware/.github/blob/main/CODE_OF_CONDUCT.md). By contributing, you agree to abide by its terms.
