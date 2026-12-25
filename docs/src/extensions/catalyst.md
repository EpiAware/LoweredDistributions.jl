# [Catalyst extension](@id extension-catalyst)

`LoweredDistributionsCatalystExt` is loaded automatically when Catalyst is available alongside LoweredDistributions.

## Scope

The extension adds the Catalyst methods of `reaction_system`, `linear_chain_reactions` and `next_generation_matrices`.
They turn a lowering into a reaction network, or into a chain of reactions between two species.
`next_generation_matrices` returns the new-infection and transition matrices of a reaction system for a set of infected species.

## Public API

The extension's docstrings render here.

```@autodocs
Modules = [Base.get_extension(LoweredDistributions, :LoweredDistributionsCatalystExt)]
```
