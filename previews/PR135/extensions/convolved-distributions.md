# ConvolvedDistributions extension

`LoweredDistributionsConvolvedDistributionsExt` is loaded automatically when ConvolvedDistributions is available alongside LoweredDistributions.

## Scope

The extension lowers a `Convolved` sum of independent delays to one lowering for the whole sum. A difference of delays is refused.

A lowered delay that starts somewhere in a uniform window, such as a day, has a closed form. ConvolvedDistributions uses it for `convolved(delay, Uniform(0, 1))`, and so does CensoredDistributions for a delay counted in days. Equal steps, such as days, share one matrix exponential.

## Public API

The extension's docstrings render here.

ConvolvedDistributions.occurrence_probability

The probability that the event occurs, below one for a defective law.

LoweredDistributions.lower

```julia
lower(c::Convolved)
```

Lower a `Convolved` (a sum of independent delays) to the `PhaseType` of their convolution: each component is lowered to its canonical phase-type and the components are folded in series. Exact — the convolution of phase-types is a phase-type — and AD-safe, so a component rate differentiates straight through.
