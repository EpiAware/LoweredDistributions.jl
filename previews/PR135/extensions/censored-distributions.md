# CensoredDistributions extension

`LoweredDistributionsCensoredDistributionsExt` is loaded automatically when CensoredDistributions is available alongside LoweredDistributions.

## Scope

A censored distribution describes how a delay is observed. The extension lowers a censored distribution to the lowering of the delay inside it, and drops the censoring.

## Public API

The extension's docstrings render here.

LoweredDistributionsCensoredDistributionsExt.LoweredDistributionsCensoredDistributionsExt

```julia
LoweredDistributionsCensoredDistributionsExt
```

Lower a censored delay by lowering the delay inside it.

Censoring is an observation process laid over a delay: interval censoring rounds the observed time to a window, and primary censoring blurs the start of the delay. Neither changes the underlying dynamics, so the lowering is the one of the inner delay and the censoring is dropped. The inner delay is taken one layer at a time through `get_dist`, so a modifier or a truncation wrapped inside is still lowered, or refused, by its own method.

LoweredDistributions.lower

Lower the delay inside a censored distribution, dropping the censoring.
