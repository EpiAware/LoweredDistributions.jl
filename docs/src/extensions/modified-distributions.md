# [ModifiedDistributions extension](@id extension-modified-distributions)

`LoweredDistributionsModifiedDistributionsExt` is loaded automatically when ModifiedDistributions is available alongside LoweredDistributions.

## Scope

The extension lowers the modifiers of a delay that carry dynamics: an `affine` rescale, a hazard change on an exponential, and `thin`.
The modifiers that only describe observation are refused.
It also adds `shift_effect` for a `PiecewiseCTMC`, which views the chain from a later time.

## Public API

The extension's docstrings render here.

```@autodocs
Modules = [Base.get_extension(LoweredDistributions, :LoweredDistributionsModifiedDistributionsExt)]
```
