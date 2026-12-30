# Catalyst: the reaction-network view

Use this backend to write a whole model with delays in it. This page is for anyone who writes models as reactions, such as SEIR. It assumes you know what such a model is, and the numbers are made up.

[Catalyst](https://docs.sciml.ai/Catalyst/stable/) holds the reactions, and [OrdinaryDiffEqTsit5](https://docs.sciml.ai/OrdinaryDiffEq/stable/) and [JumpProcesses](https://docs.sciml.ai/JumpProcesses/stable/) solve them.

```julia
using LoweredDistributions, Distributions
using Catalyst, OrdinaryDiffEqTsit5
using CairoMakie, AlgebraOfGraphics, DataFramesMeta

CairoMakie.activate!(type = "png", px_per_unit = 2)
set_theme!(theme_latexfonts(); fontsize = 14)
```

## Delays on reactions

A plain reaction happens at a rate, so the time people wait for it is exponential. A `delay` label gives that time another distribution, and the rate is then written `waits`. The dollar sign passes the distribution in from outside the network.

```julia
seir = @reaction_network begin
    b / N, S + I --> E + I
    waits, E --> I, [delay = $(Gamma(2.0, 1.5))]
    waits, I --> R, [delay = $(Gamma(3.0, 1.6))]
end
```

```
Model ##ReactionSystem#151:
Unknowns (4): see unknowns(##ReactionSystem#151)
  S(t)
  I(t)
  E(t)
  R(t)
Parameters (3): see parameters(##ReactionSystem#151)
  b
  N
  waits
```

`lower` turns each delay into stages and gives back an ordinary network.

```julia
model = lower(seir)
reactions(model)
```

```
8-element Vector{Catalyst.Reaction}:
 b / N, S + I_1 --> E_1 + I_1
 b / N, S + I_2 --> E_1 + I_2
 b / N, S + I_3 --> E_1 + I_3
 E_to_I_rate1, E_1 --> E_2
 E_to_I_rate2, E_2 --> I_1
 I_to_R_rate1, I_1 --> I_2
 I_to_R_rate2, I_2 --> I_3
 I_to_R_rate3, I_3 --> R
```

People who are latent are now in `E_1` or `E_2`, and `E` is both together. A delay starts when someone enters, so the first cases go in `I_1`.

The same model with exponential delays of the same mean shows what the distributions change.

```julia
exponential = lower(
    @reaction_network begin
        b / N, S + I --> E + I
        waits, E --> I, [delay = $(Exponential(3.0))]
        waits, I --> R, [delay = $(Exponential(4.8))]
    end
)

function start(model)
    first_cases = Dict(:S => 990.0, :I_1 => 10.0)
    return [
        x => get(first_cases, Catalyst.getname(x), 0.0) for x in species(model)
    ]
end
function epidemic(model, times)
    problem = ODEProblem(
        model, [start(model); :b => 0.5; :N => 1000.0], (0.0, last(times))
    )
    return solve(problem, Tsit5())(times; idxs = model.I).u
end

times = 0:0.5:80
curves = vcat(
    DataFrame(
        day = times, infectious = epidemic(model, times), delays = "Gamma"
    ),
    DataFrame(
        day = times, infectious = epidemic(exponential, times),
        delays = "Exponential"
    )
)
draw(
    data(curves) *
        mapping(
        :day => "Day", :infectious => "Infectious people";
        color = :delays => "Delays"
    ) * visual(Lines, linewidth = 2)
)
```

Each case infects the same number of people in both, but the epidemic is faster and sharper when delays vary less.

## Several ways out

Two delays out of one species race, and whichever ends first decides. To send people different ways after one stay, give each way a `share`. Here 3 in 10 people go from a ward to intensive care.

```julia
hospital = lower(
    @reaction_network begin
        waits, Ward --> ICU, [delay = $(Gamma(2.0, 3.0)), share = 0.3]
        waits, Ward --> Home, [delay = $(Gamma(2.0, 3.0)), share = 0.7]
        waits, ICU --> Left, [delay = $(Gamma(3.0, 4.0))]
    end
)
admitted = [x => 0.0 for x in species(hospital)]
admitted[1] = hospital.Ward_1 => 100.0
stay = solve(ODEProblem(hospital, admitted, (0.0, 40.0)), Tsit5())
days = 0:0.25:40
in_beds(species, bed) =
    DataFrame(; day = days, people = stay(days; idxs = species).u, bed)
beds = vcat(
    in_beds(hospital.Ward, "Ward"), in_beds(hospital.ICU, "Intensive care")
)
draw(
    data(beds) *
        mapping(:day => "Day", :people => "People"; color = :bed => "Bed") *
        visual(Lines, linewidth = 2)
)
```

Intensive care is fullest around day 10, when most people have left the ward, and it empties more slowly.

## One person's course as a tree

The course of one person can be written as a tree, with [ComposedDistributions](https://composeddistributions.epiaware.org/dev/). Here people are latent, then ill, and then 1 in 5 die and the others recover. Each end has a delay of its own.

```julia
using ComposedDistributions

course = sequential(
    :ill => Gamma(2.0, 1.5),
    :over => resolve(
        :died => (Gamma(2.0, 6.0), 0.2), :recovered => Gamma(3.0, 1.6)
    )
)
```

```
Sequential (2 steps)
├─ ill: Gamma(2.0, 1.5)
└─ over: Resolve (2 outcomes)
   ├─ died (p = 0.2): Gamma(2.0, 6.0)
   └─ recovered (p = 0.8): Gamma(3.0, 1.6)

```

`lower(course, ReactionSystem)` writes it as a network, with a species for each event. `ill` is everyone who has become ill and has not yet died or recovered.

```julia
person = lower(course, ReactionSystem; start = :latent)
```

```
Model course:
Unknowns (4): see unknowns(course)
  latent(t)
  ill(t)
  died(t)
  recovered(t)
Parameters (2): see parameters(course)
  waits
  ill_to_died_share
```

Infection is then added with Catalyst's own `extend`, and `lower` turns the delays into stages as before.

```julia
infection = @network_component begin
    b / N, S + ill --> latent + ill
end
outbreak = lower(complete(extend(infection, person; name = :outbreak)))
parameters(outbreak)
```

```
10-element Vector{SymbolicUtils.BasicSymbolicImpl.var"typeof(BasicSymbolicImpl)"{SymbolicUtils.SymReal}}:
 ill_to_died_share
 b
 N
 latent_to_ill_rate1
 latent_to_ill_rate2
 ill_to_died_rate1
 ill_to_recovered_rate1
 ill_to_recovered_rate2
 ill_to_died_rate2
 ill_to_recovered_rate3
```

The chance of dying is a parameter, `ill_to_died_share`, so it can change without building the network again.

```julia
begun = [
    x => get(Dict(:S => 950.0, :latent_1 => 50.0), Catalyst.getname(x), 0.0)
        for x in species(outbreak)
]
deaths = mapreduce(vcat, (0.1, 0.2, 0.4)) do chance
    values = [:b => 0.35, :N => 1000.0, :ill_to_died_share => chance]
    solution = solve(
        ODEProblem(outbreak, [begun; values], (0.0, 80.0)), Tsit5()
    )
    DataFrame(
        day = times, died = solution(times; idxs = outbreak.died).u,
        chance = string(chance)
    )
end
draw(
    data(deaths) *
        mapping(
        :day => "Day", :died => "Deaths"; color = :chance => "Chance of dying"
    ) * visual(Lines, linewidth = 2)
)
```

Deaths more than double when the chance does, as people who die are ill for longer here and infect more others.

## Counts on each day

Data are often counts by day, such as new infections or admissions. With the target `Expectation`, `lower` gives the expected counts from the same network, with the delays as they are and no stages. The example below also uses [CensoredDistributions](https://censoreddistributions.epiaware.org/dev/) and [ComposableRecurrences](https://composablerecurrences.epiaware.org/dev/).

Here 1 in 10 people go to hospital.

```julia
using CensoredDistributions, ComposableRecurrences
using LoweredDistributions: Expectation

seihr = @reaction_network begin
    b, S + I --> E + I
    waits, E --> I, [delay = $(Gamma(2.0, 1.5))]
    waits, I --> H, [delay = $(Gamma(2.0, 3.0)), share = 0.1]
    waits, I --> R, [delay = $(Gamma(3.0, 1.6)), share = 0.9]
end
daily = lower(
    seihr, Expectation; values = [:S => 4990, :b => 9.5e-5], max_delay = 60
)
keys(daily)
```

```
(:E, :I, :H, :R)
```

There is one operator for each species that people enter. `daily.E` takes contact relative to usual on each day, and gives new infections. The others take the counts of infections, and give the counts of people who enter their species. These are the people infected and admitted by day 80.

```julia
first_cases = [10.0]
infected = daily.E(1.0; history = first_cases, stop = 79)
admitted = daily.H([first_cases; infected])
round.(Int, (sum(first_cases) + sum(infected), sum(admitted)))
```

```
(4340, 431)
```

Contact can change from day to day. Here there is 40% less contact than usual for a month.

```julia
contact = [30 <= day < 60 ? 0.6 : 1.0 for day in 2:80]
fewer_infected = daily.E(contact; history = first_cases)
fewer_admitted = daily.H([first_cases; fewer_infected])

by_day(people, entered, contact) =
    DataFrame(; day = eachindex(people), people, entered, contact)
counts = vcat(
    by_day([first_cases; infected], "Infected", "As usual"),
    by_day([first_cases; fewer_infected], "Infected", "Less on days 30 to 59"),
    by_day(admitted, "Admitted", "As usual"),
    by_day(fewer_admitted, "Admitted", "Less on days 30 to 59")
)
draw(
    data(counts) *
        mapping(
        :day => "Day", :people => "People each day";
        color = :contact => "Contact",
        layout = :entered => sorter("Infected", "Admitted")
    ) * visual(Lines, linewidth = 2);
    facet = (; linkyaxes = :none)
)
```

Infections drop on the first day of less contact. Admissions grow more slowly a few days later, and their peak is about half as high.

The counts treat people as spread evenly over each day, so they are an approximation. It closes in on the solution of the network's ODE as the step gets shorter, which `width` sets.

### In a fit

A fit asks for the counts at many values of the parameters. Leave out `values` to get a function of them, which reads the network once. Here `b` is not known, and the data are the admissions above as whole numbers.

```julia
counts_at = lower(seihr, Expectation; max_delay = 60)
observed = round.(Int, admitted)

function log_density(b)
    daily = counts_at((; S = 4990, b))
    infected = daily.E(1.0; history = first_cases, stop = 79)
    expected = daily.H([first_cases; infected])
    return sum(logpdf.(Poisson.(expected), observed))
end
tries = 7.0e-5:5.0e-6:1.2e-4
tries[argmax(log_density.(tries))]
```

```
9.5e-5
```

The most likely of these is the `b` that the data came from.

## One person at a time

The same network runs as random jumps, which matters when few people are infected. Each line is an outbreak that starts from 3 cases.

```julia
using JumpProcesses, Random

few = [
    x => get(Dict(:S => 997, :I_1 => 3), Catalyst.getname(x), 0)
        for x in species(model)
]
jumps = JumpProblem(
    model, [few; :b => 0.4; :N => 1000.0], (0.0, 80.0);
    save_positions = (false, false)
)
rng = Xoshiro(1)
outbreaks = mapreduce(vcat, 1:20) do outbreak
    path = solve(jumps, SSAStepper(); rng, saveat = 1.0)
    DataFrame(; day = path.t, infectious = path[model.I], outbreak)
end
draw(
    data(outbreaks) *
        mapping(
        :day => "Day", :infectious => "Infectious people";
        group = :outbreak => nonnumeric
    ) * visual(Lines; color = (:steelblue, 0.6))
)
```

Some outbreaks die out, and the others take off at different times.

## Fitting a delay

The scale of a delay can be a parameter of the network, so a fit changes it like any other. `Erlang(k, θ)` is the `Gamma` with a whole number `k` of stages, and its mean is `k` times `θ`.

```julia
@parameters latent infectious

fitted = lower(
    @reaction_network begin
        b / N, S + I --> E + I
        waits, E --> I, [delay = $(Erlang(2, latent))]
        waits, I --> R, [delay = $(Erlang(3, infectious))]
    end
)
parameters(fitted)
```

```
4-element Vector{SymbolicUtils.BasicSymbolicImpl.var"typeof(BasicSymbolicImpl)"{SymbolicUtils.SymReal}}:
 b
 N
 latent
 infectious
```

Setting the parameters does not build the network again, so it is fast enough for every step of a fit. `build_initializeprob = false` skips a step that works out starting numbers, which takes about a quarter of the time in a small model. Leave it out when a starting number depends on a parameter.

```julia
problem = ODEProblem(
    fitted, [
        start(fitted); :b => 0.5; :N => 1000.0; latent => 1.5;
        infectious => 1.6
    ], (0.0, 80.0); build_initializeprob = false
)
periods = mapreduce(vcat, (3.0, 4.8, 7.0)) do days
    solution = solve(remake(problem; p = [infectious => days / 3]), Tsit5())
    DataFrame(
        day = times, infectious = solution(times; idxs = fitted.I).u,
        days = string(days)
    )
end
draw(
    data(periods) *
        mapping(
        :day => "Day", :infectious => "Infectious people";
        color = :days => "Days infectious"
    ) * visual(Lines, linewidth = 2)
)
```

Longer infectious periods make more cases, as each infects people for longer.

A delay that is not an `Erlang`, such as a `LogNormal`, can't have a parameter inside it. Its rates are parameters of the network instead, and `linear_chain_rates` gives their values for another delay with as many stages.

```julia
using LoweredDistributions: linear_chain_rates

rounded = lower(
    @reaction_network begin
        waits, E --> I, [delay = $(LogNormal(1.0, 0.6))]
    end
)
parameters(rounded) .=> linear_chain_rates(LogNormal(1.2, 0.6), :E, :I)
```

```
2-element Vector{Pair{SymbolicUtils.BasicSymbolicImpl.var"typeof(BasicSymbolicImpl)"{SymbolicUtils.SymReal}, Float64}}:
 E_to_I_rate1 => 0.503157106119513
 E_to_I_rate2 => 0.503157106119513
```

## Gradients

No single way of setting the parameters works with every gradient backend, so choose the backend before writing the model.

| Backend                     | `setp_oop` | `SciMLStructures.replace`         |
|:--------------------------- |:---------- |:--------------------------------- |
| ForwardDiff, ReverseDiff    | works      | works                             |
| Enzyme, forward and reverse | works      | error in strict mode, the default |
| Mooncake, forward           | works      | works                             |
| Mooncake, reverse           | error      | works                             |

`setp_oop` comes from ModelingToolkitBase, and sets the parameters you name. `SciMLStructures.replace` takes all of them in one vector.

## Age groups and places

A model with groups is a loop that adds the reactions of each group. Give the copies of a delay one `delay_name`, so that they share its parameters. When people move between two groups in the middle of a delay, label that reaction `keep_stage = true`, so that they carry on where they were.
