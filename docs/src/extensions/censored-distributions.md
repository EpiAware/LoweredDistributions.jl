# [CensoredDistributions extension](@id extension-censored-distributions)

`LoweredDistributionsCensoredDistributionsExt` is loaded automatically when CensoredDistributions is available alongside LoweredDistributions.

## Scope

A censored distribution describes how a delay is observed.
The extension lowers a censored distribution to the lowering of the delay inside it, and drops the censoring.

## Public API

The extension's docstrings render here.

```@autodocs
Modules = [Base.get_extension(LoweredDistributions, :LoweredDistributionsCensoredDistributionsExt)]
```
