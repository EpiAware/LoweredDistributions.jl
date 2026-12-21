# [ChainRulesCore + SciMLBase extension](@id extension-odeadjoint)

`LoweredDistributionsODEAdjointExt` is loaded automatically when ChainRulesCore + SciMLBase is available alongside LoweredDistributions.

## Scope

The extension adds the reverse-mode derivative of a solve of an `ode_problem`.
ReverseDiff, Mooncake and Enzyme can then differentiate the solve without SciMLSensitivity.

## Public API

The extension's docstrings render here.

```@autodocs
Modules = [Base.get_extension(LoweredDistributions, :LoweredDistributionsODEAdjointExt)]
```
