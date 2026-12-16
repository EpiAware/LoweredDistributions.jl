# JumpProcesses: the exact stochastic view

Start from a lowering — a `Gamma(3, 1.5)` delay as its chain — the same starting point every backend page uses. See [Lowering a distribution to a dynamical system](/tutorials/lowering-backends#lowering-backends) for what `lower` does.

```julia
using LoweredDistributions
using LoweredDistributions: jump_problem
using Distributions

d = Gamma(3.0, 1.5)
chain = lower(d)
```

```
ErlangChain(3 compartments)
```

`jump_problem` puts a single individual in the entry state and lets it jump between states at the generator's rates. Solving with `SSAStepper()` draws one exact sample path of the underlying Markov chain, so the time it first reaches the absorbing state is one exact draw from `d`.

```julia
using JumpProcesses
using Random
using Statistics
using CairoMakie
using AlgebraOfGraphics
using DataFramesMeta

CairoMakie.activate!(type = "png", px_per_unit = 2)
set_theme!(theme_latexfonts(); fontsize = 14)

jprob = jump_problem(chain, (0.0, 100.0))
jsol = solve(jprob, SSAStepper())
jsol.u[end]        # the individual has ended in the absorbed compartment
```

```
4-element Vector{Int64}:
 0
 0
 0
 1
```

The absorption time is the first time the last (absorbed) compartment holds the individual. A path that has not absorbed by the end of `tspan` has no absorption time at all, so say that rather than return a wrong number: for this delay the span is more than twenty means, but a heavier-tailed one would need a longer one.

```julia
function absorption_time(s)
    i = findfirst(u -> u[end] == 1, s.u)
    i === nothing &&
        error(
        "the individual had not absorbed by the end of tspan; " *
            "extend it and simulate again"
    )
    return s.t[i]
end

absorption_time(jsol)
```

```
0.5835279437648827
```

Each path is a piecewise-constant hop between states, so a handful of them plotted as step trajectories shows the individual, stochastic realisations this backend draws — several individuals jumping through the chain at different times, each absorbing on its own schedule.

```julia
Random.seed!(20_260_701)
function path_df(p)
    s = solve(jump_problem(chain, (0.0, 15.0)), SSAStepper())
    states = [findfirst(==(1), u) for u in s.u]
    return DataFrame(t = s.t, state = states, path = "path $p")
end
paths_df = reduce(vcat, path_df(p) for p in 1:6)
draw(
    data(paths_df) *
        mapping(:t, :state, color = :path) *
        visual(Stairs; step = :post);
    axis = (xlabel = "Time", ylabel = "State index (chain phases, then absorbed)")
)
```

One path is a single draw, so draw many and compare their mean and standard deviation with the distribution we lowered. This is a stochastic check, so it agrees to Monte Carlo error rather than to solver tolerance.

```julia
Random.seed!(20_260_714)
draws = [
    absorption_time(solve(jump_problem(chain, (0.0, 100.0)), SSAStepper()))
        for _ in 1:2000
]

println(
    "simulated mean = ", round(mean(draws); digits = 3),
    "   Gamma mean = ", round(mean(d); digits = 3)
)
println(
    "simulated sd   = ", round(std(draws); digits = 3),
    "   Gamma sd   = ", round(std(d); digits = 3)
)
```

```
simulated mean = 4.551   Gamma mean = 4.5
simulated sd   = 2.68   Gamma sd   = 2.598

```

Plotting the 2000 draws as a normalised histogram against the exact density is the direct visual check: the simulated absorption times land on the delay we lowered.

```julia
ts_grid = 0.0:0.05:15.0
density_df = DataFrame(t = collect(ts_grid), density = pdf.(d, ts_grid))
draw(
    (
        data((t = draws,)) * mapping(:t) *
            AlgebraOfGraphics.density(datalimits = (0.0, 15.0))
    ) +
        (data(density_df) * mapping(:t, :density) * visual(Lines, linewidth = 2));
    axis = (xlabel = "Absorption time", ylabel = "Density")
)
```
