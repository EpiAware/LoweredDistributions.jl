# The forms a lowering can take

`lower` returns one of three representations, chosen from the value of the distribution you give it. This page shows each one, what triggers it, and whether it is exact or fitted.

The choice is driven by the squared coefficient of variation, `c² = var / mean²`, which measures dispersion relative to an exponential. An exponential has `c² = 1`, a tighter delay has `c² < 1`, and a heavier-tailed one has `c² > 1`.

```julia
using LoweredDistributions, Distributions
using LoweredDistributions: lowering_to_distribution
```

## Exponential delays lower to a two-state CTMC

An `Exponential` is memoryless, so no chain of compartments is needed: a single `on` state leaving to `absorbed` at the rate reproduces it exactly.

```julia
lower(Exponential(2.0))
```

```ansi
CTMC continuous-time Markov chain
  states: on, absorbed
  on -> absorbed @ rate 0.5

```

## Under- and equally-dispersed delays lower to an `ErlangChain`

When `c² ≤ 1` the delay is at least as tight as an exponential, so it is represented as compartments in series. A `Gamma` with integer shape is exactly that many compartments, so this lowering is exact rather than fitted.

```julia
lower(Gamma(3.0, 1.5))
```

```ansi
ErlangChain(3 compartments)
```

A delay with no exact chain, such as a LogNormal, still lowers to an `ErlangChain`. Its mean is exact, and its variance is as near as a whole number of stages allows.

```julia
lower(LogNormal(0.0, 0.5))      # c² ≈ 0.28 ≤ 1
```

```ansi
ErlangChain(4 compartments)
```

## Over-dispersed delays lower to a branching `PhaseType`

When `c² > 1` no chain in series can reproduce the spread, so the fit branches instead: a mixture over phases, matching the first two moments.

```julia
lower(Gamma(0.5, 1.0))          # c² = 2 > 1
```

```ansi
PhaseType(2 phases)
```

## Asking for the canonical form directly

The three forms above are what `lower` picks for you, so its return type is a `Union` that only resolves once the value is known. Every representation also converts to one canonical `PhaseType(α, S)`: an initial distribution `α` over transient phases, and a sub-generator `S` whose row shortfalls are the exit rates to the absorbing state. This is the shape every backend extension consumes.

Passing `PhaseType` as a second argument returns that canonical form directly, in one step and with a single concrete return type. This is the form to differentiate through, and the one to reach for when the structure varies at runtime.

```julia
lower(Gamma(3.0, 1.5), PhaseType)
```

```ansi
PhaseType(3 phases)
```

Because the return type no longer depends on the value, the over-dispersed case looks the same from the outside.

```julia
lower(Gamma(0.5, 1.0), PhaseType)
```

```ansi
PhaseType(2 phases)
```

A fixed phase count is available too, which sidesteps the dispersion criterion entirely.

```julia
lower(Gamma(3.0, 1.5), PhaseType; phases = 5)
```

```ansi
PhaseType(5 phases)
```

## Where `Coxian` fits

[`Coxian`](/lib/public#LoweredDistributions.Coxian) is a fourth representation the package carries, but `lower` never returns one. It is the intermediate hop used when converting an `ErlangChain` to its canonical form, and it is available by explicit conversion if you want a Coxian view of a chain.

```julia
Coxian(lower(Gamma(3.0, 1.5)))
```

```ansi
Coxian(3 phases)
```

## Going back

`lowering_to_distribution` reads a lowering back as a distribution. With one argument it returns the lowering's own law, exactly: a homogeneous chain is a `Gamma`, a single phase an `Exponential`, and anything else a `PhaseTypeDist` whose density is closed form.

```julia
lowering_to_distribution(lower(Gamma(3.0, 1.5)))
```

```ansi
Gamma distribution
Parameters:
  α = 3.0
  θ = 1.5
```

```julia
lowering_to_distribution(lower(Gamma(0.5, 1.0)))
```

```ansi
PhaseTypeDist distribution
Parameters:
  α          = [0.7886751345948129, 0.21132486540518713]
  S          = [-3.1547005383792515 0.0; 0.0 -0.8452994616207485]
  occurrence = 1.0
```

The family a delay started as cannot be read back from a lowering. `lower` keeps only the mean and `c²`, so `LogNormal(0, 0.5)` and a moment-matched `Gamma` land on the same chain. Naming a target family as a second argument is the explicit request to project onto it.

```julia
lowering_to_distribution(lower(LogNormal(0.0, 0.5)), LogNormal)
```

```ansi
LogNormal distribution
Parameters:
  μ = 0.013428224342895104
  σ = 0.4723807270774389
```

That round trip is not the identity. The mean survives, but `lower` quantised `c²` onto the `1/k` grid on the way down, so the recovered variance sits on that grid too.

## Summary

| Input                 | `c²`  | `lower` returns                                               | Exact or fitted            |
|:--------------------- |:----- |:------------------------------------------------------------- |:-------------------------- |
| `Exponential`         | `= 1` | [`CTMC`](/lib/public#LoweredDistributions.CTMC)               | exact                      |
| integer-shape `Gamma` | `≤ 1` | [`ErlangChain`](/lib/public#LoweredDistributions.ErlangChain) | exact                      |
| other `c² ≤ 1` delays | `≤ 1` | [`ErlangChain`](/lib/public#LoweredDistributions.ErlangChain) | mean, and nearest variance |
| `c² > 1` delays       | `> 1` | [`PhaseType`](/lib/public#LoweredDistributions.PhaseType)     | mean and variance          |

`lower(dist, PhaseType)` returns the canonical `(α, S)` for any of these. [`Coxian`](/lib/public#LoweredDistributions.Coxian) is reachable by conversion, not from `lower`.

See the [lowering tutorial](/tutorials/lowering-backends#lowering-backends) for the backends that use a lowering.
