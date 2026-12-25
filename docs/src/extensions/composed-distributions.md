# [ComposedDistributions extension](@id extension-composed-distributions)

`LoweredDistributionsComposedDistributionsExt` is loaded automatically when ComposedDistributions is available alongside LoweredDistributions.

## Scope

The extension lowers a composed tree of delays to one lowering for the whole tree.
It also adds `flat_dimension` and `reconstruct` for lowered objects.
A lowering can then be fitted through the same flat parameter vector as a composed tree.

## Public API

The extension's docstrings render here.

```@autodocs
Modules = [Base.get_extension(LoweredDistributions, :LoweredDistributionsComposedDistributionsExt)]
```
