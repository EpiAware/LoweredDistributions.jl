# Composing delays

`lower` takes a sum of delays, or a chain of named steps, as readily as a single delay. The result has one set of compartments for the whole pathway.

```julia
using LoweredDistributions
using LoweredDistributions: ode_problem
using Distributions
using ConvolvedDistributions
using ComposedDistributions
using ModifiedDistributions
using SciMLBase
using OrdinaryDiffEqTsit5
using CairoMakie
using AlgebraOfGraphics
using DataFramesMeta

CairoMakie.activate!(type = "png", px_per_unit = 2)
set_theme!(theme_latexfonts(); fontsize = 14)
```

Each figure below shows the share of people who have finished the delay.

```julia
function finished(lowering, label; ts = collect(0.0:0.1:20.0))
    sol = solve(ode_problem(lowering, (0.0, last(ts))), Tsit5())
    return DataFrame(t = ts, share = [sol(t)[end] for t in ts], delay = label)
end
function compare(curves...)
    return draw(
        data(vcat(curves...)) *
            mapping(:t, :share, color = :delay => presorted) *
            visual(Lines, linewidth = 2);
        axis = (xlabel = "Time (days)", ylabel = "Share finished")
    )
end;
```

## A sum of delays

`convolved`, from [ConvolvedDistributions.jl](https://github.com/EpiAware/ConvolvedDistributions.jl), adds delays together. A `Gamma(2, 1.5)` stage has two compartments and an `Exponential` stage has one, so the total has three.

```julia
incubation = Gamma(2.0, 1.5)
reporting = Exponential(3.0)
total = lower(convolved(incubation, reporting))
```

```
PhaseType(3 phases)
```

```julia
compare(
    finished(lower(incubation), "incubation"),
    finished(total, "incubation and reporting")
)
```

## A chain of named steps

`sequential`, from [ComposedDistributions.jl](https://github.com/EpiAware/ComposedDistributions.jl), does the same with a name for each step. A step can be changed first with [ModifiedDistributions.jl](https://github.com/EpiAware/ModifiedDistributions.jl). Here reporting takes twice as long.

```julia
slower = sequential(
    :incubation => incubation,
    :reporting => affine(reporting; scale = 2.0)
)
compare(
    finished(total, "original"),
    finished(lower(slower), "reporting takes twice as long")
)
```

## Delays that cannot be lowered

A `Difference` can be negative and a `Product` is not a sum, so neither can be turned into compartments, and `lower` gives an error. The same is true of a delay with a fixed shift, a `weight`, or a changed hazard on anything but an `Exponential`.
