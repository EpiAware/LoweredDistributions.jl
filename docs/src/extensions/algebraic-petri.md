# [AlgebraicPetri extension](@id extension-algebraic-petri)

`LoweredDistributionsAlgebraicPetriExt` is loaded automatically when AlgebraicPetri is available alongside LoweredDistributions.

## Scope

The extension adds the `petri_net` method for a lowering.
It reads the same generator as `ode_problem` and returns a `LabelledPetriNet` with the rate and initial-condition `Dict`s that AlgebraicPetri's `vectorfield` needs.

## Using it

AlgebraicPetri 0.10 caps Catalyst at 13, so the extension cannot load in this documentation environment alongside the Catalyst 16 extension.
The [AlgebraicPetri tutorial](@ref backend-petri) runs the demo in its own environment and shows the output.
