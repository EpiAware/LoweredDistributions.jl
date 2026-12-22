# Fitting a lowered distribution under AD, stably

To fit a lowered delay inside a gradient-based sampler (Turing, say), the lowering has to be differentiable. Lowering splits into two parts:
- a **continuous** part — the phase **rate** — which an AD dual flows through cleanly;

- a **discrete** part — the phase **count** `k`. The adaptive fit sets `k = round(1 / c²)`: a step function that also changes the `(α, S)` matrix dimension. You cannot differentiate through choosing how many compartments there are.

So an adaptive lowering that re-derives `k` from a sampled parameter is not AD-stable: a parameter crossing a rounding boundary steps `k` and the gradient is undefined there. The recipe is to **fix the count outside the model and infer only the rate**.

```julia
using LoweredDistributions
using Distributions
```

`lower(d, PhaseType; phases = k)` builds a fixed `k`-stage Erlang whose rate matches `mean(d)`. The structure, and the `(α, S)` dimension, is the same whatever the distribution's value, so only the rate carries an AD dual.

```julia
lower(Gamma(3.0, 1.5), PhaseType; phases = 5)
```

```ansi
PhaseType(5 phases)
```

## The gradient exists, even where the adaptive count would step

Differentiate the mean of a fixed-5-phase lowering of `Gamma(α, 1)` with respect to the shape `α`. The mean is `α`, so the derivative is exactly one, and it stays exact across `α` values where the _adaptive_ count `round(α)` would jump.

```julia
using ForwardDiff
using LinearAlgebra

# Mean of a phase-type: α'(-S)⁻¹1. With `phases` fixed it equals `mean(dist)`.
function fixed_mean(α)
    p = lower(Gamma(α, 1.0), PhaseType; phases = 5)
    return -sum(transpose(p.α) * inv(p.S))
end

ForwardDiff.derivative(fixed_mean, 3.0)   # d/dα mean = 1.0, no step at α = 3.5
```

```ansi
1.0000000000000004
```

## Refitting: `with_parameters`, not another `lower`

`phases` is fixed once, above, by the call to `lower`. A fitting loop that then calls `lower` again for every new candidate value throws that away: it re-derives `k = round(1 / c²)` from whatever the value happens to be, which is exactly the non-differentiable step the fixed-`phases` recipe exists to avoid, and it repeats the extra work of choosing a structure that has already been chosen.

The structure-preserving alternative is [`with_parameters`](/lib/public#LoweredDistributions.with_parameters): it rebuilds a lowering with new continuous parameters and the same structure, so it is the operation to call inside the differentiated region — a sampler, an optimiser — once `lower` has fixed `phases` outside it. [`parameters`](/lib/public#LoweredDistributions.parameters) reads the continuous values back out, and `with_parameters(l, parameters(l)) == l` is the round trip between them.

```julia
using LoweredDistributions: with_parameters, parameters

p = lower(Gamma(3.0, 1.5), PhaseType; phases = 5)
parameters(p)                            # (; α, S) — the continuous values

p2 = with_parameters(p, (; α = p.α, S = 2 .* p.S))   # same 5 phases, new rates
with_parameters(p2, parameters(p2)) == p2            # the round trip
```

```ansi
true
```

ComposedDistributions' `reconstruct` rebuilds the same object from a flat vector — the form a sampler actually carries a proposal in, and the one whose `eltype` an AD dual flows through:

```julia
using ComposedDistributions: reconstruct

reconstruct(p, vcat(p.α, vec(p.S))) == p
```

```ansi
true
```

Inside a fitting loop this is the whole difference: `lower` runs once, outside the loop, to choose `phases`; `with_parameters` runs on every iteration, inside it, to move the continuous parameters without touching the structure `lower` chose. Re-`lower`ing per iteration instead is both more expensive — it repeats a decision already made — and, for anything but a hand-fixed `phases`, reintroduces the rounding-boundary step this page starts from.

## The failure mode to avoid
- **Letting `k` depend on a sampled parameter**: `lower(d, PhaseType)` without `phases` re-derives `k = round(1 / c²)` from the value, so the dimension steps at rounding boundaries and the gradient is undefined there. Fix `k`; infer the rate with `with_parameters`.

## See also
- `lower(dist, PhaseType)` (Public API) for the full rationale — the type-instability this recipe avoids, and the `max_phases` memory cost fixing `phases` also sidesteps.

- [`with_parameters`](/lib/public#LoweredDistributions.with_parameters) / [`parameters`](/lib/public#LoweredDistributions.parameters) (Public API) for every lowered type's parameter shape, not just `PhaseType`'s.
