# Catalyst: the reaction-network view

Use this backend to put a delay inside a larger model. Here an SIR model gets an infectious period that follows `Gamma(3, 1.5)` in place of the usual exponential.

```julia
using LoweredDistributions
using LoweredDistributions: linear_chain_reactions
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
3-element Vector{Catalyst.Reaction}:
 0.6666666666666666, I --> I2
 0.6666666666666666, I2 --> I3
 0.6666666666666666, I3 --> R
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
