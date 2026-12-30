# Fitting a lowered distribution under AD, stably

A gradient-based sampler such as Turing's needs a likelihood that changes smoothly with the parameters. By default `lower` chooses the number of compartments from the delay, so the number jumps as a parameter moves. Fix the number of compartments once, and let only their rates change. A compiled ReverseDiff tape needs this: it keeps the number it was recorded with, and gives an error when a delay needs another.

```julia
using LoweredDistributions
using LoweredDistributions: lowering_to_distribution, parameters, with_parameters
using Distributions
using ForwardDiff
using CairoMakie
using AlgebraOfGraphics
using DataFramesMeta

CairoMakie.activate!(type = "png", px_per_unit = 2)
set_theme!(theme_latexfonts(); fontsize = 14)
```

## Fix the number of compartments

`phases` sets the number of compartments, with rates that match the mean of the delay.

```julia
lower(Gamma(3.0, 1.5), PhaseType; phases = 5)
```

```ansi
PhaseType(5 phases)
```

The chance of finishing within five days then has a smooth gradient in the mean delay.

```julia
function finished_by_day_5(m)
    chain = lower(Gamma(3.0, m / 3), PhaseType; phases = 5)
    return cdf(lowering_to_distribution(chain), 5.0)
end

m = collect(2.0:0.05:10.0)
quantities = ["chance of finishing", "gradient in the mean"]
curves = DataFrame(
    m = repeat(m, 2),
    value = [finished_by_day_5.(m); ForwardDiff.derivative.(finished_by_day_5, m)],
    quantity = repeat(quantities; inner = length(m))
)
draw(
    data(curves) *
        mapping(:m, :value, layout = :quantity) *
        visual(Lines, linewidth = 2);
    axis = (xlabel = "Mean delay (days)", ylabel = "Value"),
    facet = (; linkyaxes = :none)
)
```

![](dlbjzby.png){width=600px height=450px}

## Change the rates inside the model

Call `lower` once, outside the model. Inside it, [`with_parameters`](/lib/public#LoweredDistributions.with_parameters) puts new rates into the same compartments, and [`parameters`](/lib/public#LoweredDistributions.parameters) reads them. Here every rate is doubled, so the delay takes half as long.

```julia
chain = lower(Gamma(3.0, 1.5), PhaseType; phases = 5)
now = parameters(chain)
faster = with_parameters(chain, (; α = now.α, S = 2 .* now.S))

ts = collect(0.0:0.05:12.0)
density(l) = pdf.(lowering_to_distribution(l), ts)
delays = DataFrame(
    t = repeat(ts, 2), density = [density(chain); density(faster)],
    rates = repeat(["original", "doubled"]; inner = length(ts))
)
draw(
    data(delays) *
        mapping(:t, :density, color = :rates => presorted) *
        visual(Lines, linewidth = 2);
    axis = (xlabel = "Delay (days)", ylabel = "Density")
)
```

![](sndxtas.png){width=600px height=450px}

A sampler carries its parameters as one vector. With ComposedDistributions loaded, `ComposedDistributions.reconstruct(chain, x)` rebuilds the compartments from that vector.

## Keep mean times away from zero

A sampler can try values far from the data. A delay so long that it never ends has a log density of `-Inf`, so the sampler turns that step down. A stage far shorter than the rest, by a factor of about a billion, is an error, as the two cannot be worked out together. A prior that keeps each mean time away from zero, such as a `LogNormal`, avoids it.

## See also
- [`lower`](/lib/public#LoweredDistributions.lower) for `phases` and `max_phases`.

- [`with_parameters`](/lib/public#LoweredDistributions.with_parameters) for the parameters of each kind of lowering.
