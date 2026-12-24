# Catalyst: the reaction-network view

Use this backend to put a delay inside a larger model. Here an SIR model gets an infectious period that follows `Gamma(3, 1.5)` in place of the usual exponential.

```julia
using LoweredDistributions
using LoweredDistributions: linear_chain_rates, linear_chain_reactions
using Distributions
using Catalyst
using OrdinaryDiffEqTsit5
using CairoMakie
using AlgebraOfGraphics
using DataFramesMeta

CairoMakie.activate!(type = "png", px_per_unit = 2)
set_theme!(theme_latexfonts(); fontsize = 14)
```

`linear_chain_reactions` gives one species for each compartment, and the reactions that move people through them to `R`. The first compartment is `I` itself.

```julia
t = Catalyst.default_t()
@species S(t) I(t) R(t)
@parameters β

stages = linear_chain_reactions(Gamma(3.0, 1.5), I, R; prefix = :I)
stages.reactions
```

```
3-element Vector{Catalyst.Reaction{SymbolicUtils.BasicSymbolicImpl.var"typeof(BasicSymbolicImpl)"{SymbolicUtils.SymReal}, Int64}}:
 I_rate1, I --> I2
 I_rate2, I2 --> I3
 I_rate3, I3 --> R
```

Anyone in a compartment can infect, and a new infection goes into `I`.

```julia
infection = [
    Reaction(β, [S, stage], [I, stage], [1, 1], [1, 1])
        for stage in stages.species if !isequal(stage, I)
]
push!(infection, Reaction(β, [S, I], [I], [1, 1], [2]))

gamma_sir = complete(
    ReactionSystem(vcat(infection, stages.reactions), t; name = :gamma_sir)
);
```

For comparison, this is the same model with an exponential infectious period of the same mean.

```julia
exponential_sir = complete(
    ReactionSystem(
        [
            Reaction(β, [S, I], [I], [1, 1], [2]),
            Reaction(1 / mean(Gamma(3.0, 1.5)), [I], [R]),
        ], t; name = :exponential_sir
    )
);
```

Both have the same reproduction number, but the epidemic is faster and sharper when infectious periods vary less.

```julia
function infectious_share(rs, stages)
    start = [
        sp => (isequal(sp, S) ? 0.999 : isequal(sp, first(stages)) ? 0.001 : 0.0)
            for sp in Catalyst.species(rs)
    ]
    sol = solve(ODEProblem(rs, [start; β => 0.5], (0.0, 60.0)), Tsit5())
    return [sum(sol(t; idxs = stage) for stage in stages) for t in 0.0:0.25:60.0]
end

times = collect(0.0:0.25:60.0)
epidemics = vcat(
    DataFrame(
        t = times, share = infectious_share(gamma_sir, stages.species),
        period = "Gamma"
    ),
    DataFrame(
        t = times, share = infectious_share(exponential_sir, [I]),
        period = "Exponential"
    )
)
draw(
    data(epidemics) *
        mapping(:t, :share, color = :period => "Infectious period") *
        visual(Lines, linewidth = 2);
    axis = (xlabel = "Time (days)", ylabel = "Share infectious")
)
```

## Try another delay without building the model again

The rates are parameters of the model, and `stages.rates` holds them. `linear_chain_rates` gives their values for another delay with the same number of stages. Setting them takes a few microseconds, so it can be done at every step of a fit.

```julia
start = [
    S => 0.999, I => 0.001, R => 0.0, (stages.species[2:end] .=> 0.0)...,
]
problem = ODEProblem(gamma_sir, [start; β => 0.5], (0.0, 60.0))

function share_with(infectious_period)
    rates = stages.rates .=> linear_chain_rates(infectious_period, I, R)
    sol = solve(remake(problem; p = rates), Tsit5())
    return [
        sum(sol(t; idxs = stage) for stage in stages.species) for t in times
    ]
end

periods = mapreduce(vcat, (3.0, 4.5, 6.0)) do days
    DataFrame(
        t = times, share = share_with(Gamma(3.0, days / 3)),
        days = string(days)
    )
end
draw(
    data(periods) *
        mapping(:t, :share, color = :days => "Mean infectious period (days)") *
        visual(Lines, linewidth = 2);
    axis = (xlabel = "Time (days)", ylabel = "Share infectious")
)
```
