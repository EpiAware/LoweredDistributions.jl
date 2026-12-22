# Extending LoweredDistributions

Most extensions belong in your own package, not in this one. `lower` dispatches on ordinary Julia types. Every backend entry point is a stub function that you can add a method to from anywhere. You do not need to be inside this repository to extend it. This page covers how, and when we would host the extension here instead.

The lowering type hierarchy is fixed. It is [`AbstractLowering`](/lib/public#LoweredDistributions.AbstractLowering), [`AbstractChainTrick`](/lib/public#LoweredDistributions.AbstractChainTrick) and four concrete representations. The four are [`ErlangChain`](/lib/public#LoweredDistributions.ErlangChain), [`Coxian`](/lib/public#LoweredDistributions.Coxian), [`PhaseType`](/lib/public#LoweredDistributions.PhaseType) and the continuous-time Markov chain [`CTMC`](/lib/public#LoweredDistributions.CTMC). Neither extension point below adds a new one.

## Giving a distribution an exact lowering

[`lower`](/lib/public#LoweredDistributions.lower) dispatches on the type of the distribution. The fallback is a moment-matched fit (`lower(d::Distribution)` in `src/lower.jl`). A distribution with a known exact chain representation gets its own method, as `lower(d::Gamma)` and `lower(d::Exponential)` do:

```julia
LoweredDistributions.lower(d::MyDistribution) = ErlangChain(d; kwargs...)
```

This is ordinary Julia dispatch on your own type, so it needs no extension mechanism. Add the method wherever `MyDistribution` is defined.

## Adding a backend from your own package

This is the path we expect most people to take, and the one we prefer.

Each backend entry point is a stub function declared here, with no method attached and marked `public`. The stubs are [`ode_problem`](/lib/public#LoweredDistributions.ode_problem), [`petri_net`](/lib/public#LoweredDistributions.petri_net), [`jump_problem`](/lib/public#LoweredDistributions.jump_problem), [`reaction_system`](/lib/public#LoweredDistributions.reaction_system) and [`linear_chain_reactions`](/lib/public#LoweredDistributions.linear_chain_reactions). They are public before any backend package is loaded, so that a downstream package can supply the method.

From your own package:
1. Take `LoweredDistributions` as a dependency, and your target backend as a `[weakdeps]` entry in _your_ `Project.toml`.

2. Register an extension in your `[extensions]` table, gated on both.

3. In that extension, add a method to the relevant stub dispatching on [`AbstractLowering`](/lib/public#LoweredDistributions.AbstractLowering), or on a narrower type if the backend only applies to one branch of the hierarchy.

Your method receives the canonical view that every backend shares. Build on the public surface. [`PhaseType`](/lib/public#LoweredDistributions.PhaseType) gives you `(α, S)`. [`CTMC`](/lib/public#LoweredDistributions.CTMC) gives you the state set and the transition rates. [`lower`](/lib/public#LoweredDistributions.lower)`(dist, PhaseType)` gives you the canonical form in one type-stable step.

>
> The four in-tree backends build on `_generator(m)` (`src/generator.jl`). It returns the full state-space generator `Q` and a default initial condition for any [`AbstractLowering`](/lib/public#LoweredDistributions.AbstractLowering). It is not exported and not marked `public`, so an out-of-tree extension should not depend on it. If your backend needs the full generator and not the phase-type view, please open an issue. We would then promote it to the public API.
>

If your extension is useful to you alone, or is specific to your modelling stack, keeping it in your package is the right end state. It stays on your release cycle and we do not gate your changes.

## When we would host it instead

We would take a backend in-tree when it has general utility. That means a widely used simulation or inference package that most users would expect to work out of the box. A bridge to a specific project's stack does not qualify.

Open an issue first. The question is whether the backend is general enough to justify us carrying it, not whether the code is good.

If we agree to host it, `ext/LoweredDistributionsSciMLBaseExt.jl` is the best template. It is the shortest of the four. It wraps the `Q` and `u0` of `_generator` as an `ODEProblem` in about a dozen lines. The in-tree checklist is then:
1. Add the target package as a `[weakdeps]` entry and register the extension in `[extensions]` in this package's `Project.toml`.

2. Declare a stub function with a docstring in `src/` and mark it `public` in `src/public.jl`.

3. Write `ext/LoweredDistributions<Backend>Ext.jl`, building on `_generator`, or on [`PhaseType`](/lib/public#LoweredDistributions.PhaseType)/[`CTMC`](/lib/public#LoweredDistributions.CTMC) directly if the backend needs the phase-type view rather than the full generator.

4. Add a tutorial under `docs/src/tutorials/`, mirroring the existing four backend tutorials, and register it in `docs/pages.jl`.

5. Check the new backend's output against the source distribution on the same delay every other backend tutorial uses.
