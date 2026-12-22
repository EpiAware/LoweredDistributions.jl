# LoweredDistributions <picture><source media="(prefers-color-scheme: dark)" srcset="docs/src/assets/logo-dark.svg"><img src="docs/src/assets/logo.svg" width="150" alt="LoweredDistributions logo" align="right"></picture>

<!-- badges:start -->
| **Documentation** | **Build Status** | **Code Quality** | **License & DOI** | **Downloads** |
|:-----------------:|:----------------:|:----------------:|:-----------------:|:-------------:|
| [![Stable](https://img.shields.io/badge/docs-stable-blue.svg)](https://lowereddistributions.epiaware.org/stable/) [![Dev](https://img.shields.io/badge/docs-dev-blue.svg)](https://lowereddistributions.epiaware.org/dev/) | [![Test](https://github.com/EpiAware/LoweredDistributions.jl/actions/workflows/test.yaml/badge.svg?branch=main)](https://github.com/EpiAware/LoweredDistributions.jl/actions/workflows/test.yaml) [![codecov](https://codecov.io/gh/EpiAware/LoweredDistributions.jl/graph/badge.svg)](https://codecov.io/gh/EpiAware/LoweredDistributions.jl) [![AD](https://github.com/EpiAware/LoweredDistributions.jl/actions/workflows/ad.yaml/badge.svg?branch=main)](https://github.com/EpiAware/LoweredDistributions.jl/actions/workflows/ad.yaml) | [![code style: runic](https://img.shields.io/badge/code_style-%E1%9A%B1%E1%9A%A2%E1%9A%BE%E1%9B%81%E1%9A%B2-black)](https://github.com/fredrikekre/Runic.jl) [![Aqua QA](https://raw.githubusercontent.com/JuliaTesting/Aqua.jl/master/badge.svg)](https://github.com/JuliaTesting/Aqua.jl) [![JET](https://img.shields.io/badge/%E2%9C%88%EF%B8%8F%20tested%20with%20-%20JET.jl%20-%20red)](https://github.com/aviatesk/JET.jl) | [![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT) | [![Downloads](https://img.shields.io/badge/dynamic/json?url=http%3A%2F%2Fjuliapkgstats.com%2Fapi%2Fv1%2Ftotal_downloads%2FLoweredDistributions&query=total_requests&label=Downloads)](https://juliapkgstats.com/pkg/LoweredDistributions) [![Downloads](https://img.shields.io/badge/dynamic/json?url=http%3A%2F%2Fjuliapkgstats.com%2Fapi%2Fv1%2Fmonthly_downloads%2FLoweredDistributions&query=total_requests&suffix=%2Fmonth&label=Downloads)](https://juliapkgstats.com/pkg/LoweredDistributions) |

| ForwardDiff | ReverseDiff (tape) | ReverseDiff (compiled) | Enzyme forward | Enzyme reverse | Mooncake reverse | Mooncake forward |
|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| [![cov ForwardDiff](https://codecov.io/gh/EpiAware/LoweredDistributions.jl/graph/badge.svg?flag=ad-forwarddiff)](https://app.codecov.io/gh/EpiAware/LoweredDistributions.jl?flags%5B0%5D=ad-forwarddiff) | [![cov ReverseDiff](https://codecov.io/gh/EpiAware/LoweredDistributions.jl/graph/badge.svg?flag=ad-reversediff)](https://app.codecov.io/gh/EpiAware/LoweredDistributions.jl?flags%5B0%5D=ad-reversediff) | [![cov ReverseDiff compiled](https://codecov.io/gh/EpiAware/LoweredDistributions.jl/graph/badge.svg?flag=ad-reversediff-compiled)](https://app.codecov.io/gh/EpiAware/LoweredDistributions.jl?flags%5B0%5D=ad-reversediff-compiled) | [![cov Enzyme forward](https://codecov.io/gh/EpiAware/LoweredDistributions.jl/graph/badge.svg?flag=ad-enzyme-forward)](https://app.codecov.io/gh/EpiAware/LoweredDistributions.jl?flags%5B0%5D=ad-enzyme-forward) | [![cov Enzyme reverse](https://codecov.io/gh/EpiAware/LoweredDistributions.jl/graph/badge.svg?flag=ad-enzyme-reverse)](https://app.codecov.io/gh/EpiAware/LoweredDistributions.jl?flags%5B0%5D=ad-enzyme-reverse) | [![cov Mooncake reverse](https://codecov.io/gh/EpiAware/LoweredDistributions.jl/graph/badge.svg?flag=ad-mooncake-reverse)](https://app.codecov.io/gh/EpiAware/LoweredDistributions.jl?flags%5B0%5D=ad-mooncake-reverse) | [![cov Mooncake forward](https://codecov.io/gh/EpiAware/LoweredDistributions.jl/graph/badge.svg?flag=ad-mooncake-forward)](https://app.codecov.io/gh/EpiAware/LoweredDistributions.jl?flags%5B0%5D=ad-mooncake-forward) |
<!-- badges:end -->

Turn a delay distribution into compartments for an ODE or stochastic model.

## Why LoweredDistributions?

- Use a delay estimated from data in a compartmental model without working out the compartments by hand.
- Get exact compartments where they exist, and otherwise an approximation with the same mean.
- Turn a whole chain of delays, or a sum of delays, into compartments at once.
- Use the result as an ODE model, a reaction network, a Petri net or a stochastic simulation.

See the [lowering tutorial](https://lowereddistributions.epiaware.org/dev/tutorials/lowering-backends) for the full hierarchy, the fitting criterion, and a worked example across all four backends.

## Getting started

A delay from onset to discharge is often several steps in series.
Here an `Erlang`-shaped admission delay is followed by an exponential stay.
Loading ComposedDistributions.jl lets `lower` take the whole composed tree at once.

```julia
using LoweredDistributions, Distributions, ComposedDistributions

delay = sequential(Gamma(3.0, 1.5), Exponential(2.0))
lower(delay)
```

The result is one phase-type for the whole chain: four compartments, three for the `Gamma` step and one for the `Exponential` step.
Every phase-type lowering converts to the canonical `PhaseType(α, S)` view, the sub-generator shape the backends consume.

```julia
PhaseType(lower(delay)).S
```

A single delay lowers the same way.
A `Gamma(3, 1.5)` is exactly three exponential compartments in series, each left at rate `1/1.5`, so it lowers to an `ErlangChain`.

```julia
lower(Gamma(3.0, 1.5))
```

Some leaves have no single lowering and are refused with an `ArgumentError`.
These include `Truncated` distributions and the deferred leaves `uncertain` and `varying` from ComposedDistributions.jl.

The [tutorial](https://lowereddistributions.epiaware.org/dev/tutorials/lowering-backends) takes one delay through all four backends and checks each against the distribution it came from.
See the [documentation](https://lowereddistributions.epiaware.org/dev/) for the tutorials and the API reference.

## Related packages

- [ComposedDistributions.jl](https://composeddistributions.epiaware.org/dev/): when you want to join the delays between events, such as symptom onset, admission and death, into one model.
- [ConvolvedDistributions.jl](https://convolveddistributions.epiaware.org/stable/): when you want the total of several delays, or the difference between two, without the steps in between.
- [CensoredDistributions.jl](https://censoreddistributions.epiaware.org/stable/): when event times are only known to the day or to a range.
- [ModifiedDistributions.jl](https://modifieddistributions.epiaware.org/dev/): when you want to rescale, shift or weight a delay, or change its hazard.
- [DistributionsInference.jl](https://distributionsinference.epiaware.org/stable/): when you want to estimate the parameters of a model from data.

## Where to learn more

- Run code with the [tutorials](https://lowereddistributions.epiaware.org/dev/tutorials/).
- Look up functions in the [API reference](https://lowereddistributions.epiaware.org/dev/lib/public).
- Read the code in the [GitHub repository](https://github.com/EpiAware/LoweredDistributions.jl).

## Getting help

For usage questions, ask on the [Julia Discourse](https://discourse.julialang.org)
(the SciML or usage categories) or the [epinowcast community forum](https://community.epinowcast.org),
our home for epidemiological modelling questions.
Please use [GitHub issues](https://github.com/EpiAware/LoweredDistributions.jl/issues)
for bug reports and feature requests only.

<!-- standard-sections:start -->
<!-- MANAGED by EpiAwarePackageTools.scaffold — do not edit between the
     markers. These standard sections are re-rendered on every update;
     edit the package-owned sections outside them, or CITATION.cff. -->

## Contributing

We welcome contributions and new contributors!
Please open an issue or pull request on [GitHub](https://github.com/EpiAware/LoweredDistributions.jl).
This package follows [ColPrac](https://github.com/SciML/ColPrac) and is formatted with [Runic](https://github.com/fredrikekre/Runic.jl).

## How to cite

If you use LoweredDistributions in your work, please cite it.
Citation metadata lives in `CITATION.cff` in the repository root, which GitHub renders as a "Cite this repository" button on the [repository page](https://github.com/EpiAware/LoweredDistributions.jl).

## Code of conduct

Please note that the LoweredDistributions project is released with a [Contributor Code of Conduct](https://github.com/EpiAware/.github/blob/main/CODE_OF_CONDUCT.md).
By contributing, you agree to abide by its terms.
<!-- standard-sections:end -->
