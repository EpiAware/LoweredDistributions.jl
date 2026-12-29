# [Catalyst extension](@id extension-catalyst)

`LoweredDistributionsCatalystExt` is loaded automatically when Catalyst is available alongside LoweredDistributions.

## Scope

With it, [`lower`](@ref) takes a Catalyst network whose reactions have delays, and turns each delay into stages.
[Catalyst: the reaction-network view](@ref backend-catalyst) shows a model with some.

With ComposedDistributions loaded as well, `LoweredDistributionsComposedDistributionsCatalystExt` lets `lower(tree, ReactionSystem)` write one person's course, a tree of steps, as such a network.

The extension adds the Catalyst methods of `reaction_system`, `linear_chain_reactions` and `next_generation_matrices`.
They turn a lowering into a reaction network, or into a chain of reactions between two species.
`next_generation_matrices` returns the new-infection and transition matrices of a reaction system for a set of infected species.

See [`reaction_system`](@ref LoweredDistributions.reaction_system), [`linear_chain_reactions`](@ref LoweredDistributions.linear_chain_reactions) and [`next_generation_matrices`](@ref LoweredDistributions.next_generation_matrices).

## Public API

The extension's docstrings render here.

```@autodocs
Modules = [
    Base.get_extension(LoweredDistributions, :LoweredDistributionsCatalystExt),
    Base.get_extension(LoweredDistributions, :LoweredDistributionsComposedDistributionsCatalystExt),
]
```
