# [ComposedDistributions + Catalyst extension](@id extension-composed-distributions-catalyst)

`LoweredDistributionsComposedDistributionsCatalystExt` is loaded automatically when ComposedDistributions and Catalyst are available alongside LoweredDistributions.

## Scope

With it, [`lower`](@ref) writes one person's course, a tree of `sequential`, `resolve` and `compete` steps, as a Catalyst network with a delay on each reaction.
Infection and other reactions can then be added, before the delays are turned into stages.
[Catalyst: the reaction-network view](@ref backend-catalyst) shows an outbreak built this way.

## Public API

The extension's docstrings render here.

```@autodocs
Modules = [Base.get_extension(LoweredDistributions, :LoweredDistributionsComposedDistributionsCatalystExt)]
```
