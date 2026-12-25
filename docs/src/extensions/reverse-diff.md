# [ChainRulesCore + ReverseDiff extension](@id extension-reverse-diff)

`LoweredDistributionsReverseDiffExt` is loaded automatically when ChainRulesCore + ReverseDiff is available alongside LoweredDistributions.

## Scope

The extension turns an array of ReverseDiff tracked values into one tracked array when a lowering is built.
ReverseDiff needs that to record a single node on its tape.

## Public API

The extension's docstrings render here.

```@autodocs
Modules = [Base.get_extension(LoweredDistributions, :LoweredDistributionsReverseDiffExt)]
```
