# JumpProcesses: the exact stochastic view

`jump_problem` simulates individuals who move from compartment to compartment at random times.

```julia
using LoweredDistributions
using LoweredDistributions: jump_problem
using Distributions
using JumpProcesses
using Random
using CairoMakie
using AlgebraOfGraphics
using DataFramesMeta

CairoMakie.activate!(type = "png", px_per_unit = 2)
set_theme!(theme_latexfonts(); fontsize = 14)
delay = Gamma(3.0, 1.5)
chain = lower(delay)
```

```
ErlangChain(3 compartments)
```

## One person at a time

Each line is one person. They pass through the three compartments and then finish.

```julia
Random.seed!(20_260_701)
function person(i)
    sol = solve(jump_problem(chain, (0.0, 15.0)), SSAStepper())
    return DataFrame(
        t = sol.t, state = [findfirst(==(1), u) for u in sol.u],
        person = "person $i"
    )
end
draw(
    data(reduce(vcat, person(i) for i in 1:5)) *
        mapping(:t, :state, color = :person) *
        visual(Stairs; step = :post, linewidth = 2);
    axis = (
        xlabel = "Time (days)", ylabel = "",
        yticks = (1:4, ["compartment 1", "compartment 2", "compartment 3", "finished"]),
    )
)
```

## A group of patients

`u0` sets how many people start in each compartment. With 30 patients who all start on the same day, the number still waiting differs from one run to the next.

```julia
ts = collect(0.0:0.1:15.0)
function waiting(run)
    prob = jump_problem(chain, (0.0, 15.0); u0 = [30, 0, 0, 0])
    sol = solve(prob, SSAStepper())
    return DataFrame(
        t = ts, waiting = [30 - sol(t)[end] for t in ts], run = run
    )
end
draw(
    data(reduce(vcat, waiting(i) for i in 1:20)) *
        mapping(:t, :waiting, group = :run => nonnumeric) *
        visual(Lines, color = (:steelblue, 0.4));
    axis = (xlabel = "Time (days)", ylabel = "Patients still waiting")
)
```
