# [ConvolvedDistributions extension](@id extension-convolved-distributions)

`LoweredDistributionsConvolvedDistributionsExt` is loaded automatically when ConvolvedDistributions is available alongside LoweredDistributions.

## Scope

The extension lowers a `Convolved` sum of independent delays to one lowering for the whole sum.
A difference of delays is refused.

A lowered delay that starts somewhere in a uniform window, such as a day, has a closed form.
ConvolvedDistributions uses it for `convolved(delay, Uniform(0, 1))`, and so does CensoredDistributions for a delay counted in days.
Equal steps, such as days, share one matrix exponential.

## Public API

The extension's docstrings render here.

```@autodocs
Modules = [Base.get_extension(LoweredDistributions, :LoweredDistributionsConvolvedDistributionsExt)]
```
