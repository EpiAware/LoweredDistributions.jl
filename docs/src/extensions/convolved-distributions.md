# [ConvolvedDistributions extension](@id extension-convolved-distributions)

`LoweredDistributionsConvolvedDistributionsExt` is loaded automatically when ConvolvedDistributions is available alongside LoweredDistributions.

## Scope

The extension lowers a `Convolved` sum of independent delays to one lowering for the whole sum.
A difference of delays is refused.

## Public API

The extension's docstrings render here.

```@autodocs
Modules = [Base.get_extension(LoweredDistributions, :LoweredDistributionsConvolvedDistributionsExt)]
```
