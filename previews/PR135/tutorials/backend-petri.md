# AlgebraicPetri: the Petri-net view

`petri_net` returns a `LabelledPetriNet` alongside the name-indexed rate and initial-condition `Dict`s that AlgebraicPetri's own `vectorfield` needs (it indexes by species and transition name, not by position). It starts from the same `Gamma(3, 1.5)` lowering as the other backends — see [Lowering a distribution to a dynamical system](/tutorials/lowering-backends#lowering-backends).

This backend's demo runs in its own environment: the package keeps one at `test/algebraic_petri`, and the demo below runs against it.

If you are reading this as a downloaded script rather than building the docs, this section needs a checked-out copy of the repository (it resolves paths relative to the package source).

```julia
using LoweredDistributions
using Distributions
using CairoMakie
using AlgebraOfGraphics
using DataFramesMeta

CairoMakie.activate!(type = "png", px_per_unit = 2)
set_theme!(theme_latexfonts(); fontsize = 14)

d = Gamma(3.0, 1.5)

petri_env = joinpath(pkgdir(LoweredDistributions), "test", "algebraic_petri")
petri_script = joinpath(
    pkgdir(LoweredDistributions), "docs",
    "algebraic_petri", "demo.jl"
)
```

```
"/home/runner/work/LoweredDistributions.jl/LoweredDistributions.jl/docs/algebraic_petri/demo.jl"
```

The demo script itself, printed from the file that is about to be run, so the page cannot drift from the code:

```julia
print(read(petri_script, String))
```

```
# Run by the getting-started tutorial in the isolated `test/algebraic_petri`
# environment (AlgebraicPetri 0.10 caps Catalyst at 13, so it cannot share an
# environment with this package's Catalyst 16 extension). Run it by hand with:
#
#   julia --project=test/algebraic_petri docs/algebraic_petri/demo.jl

using LoweredDistributions, Distributions, AlgebraicPetri
using LoweredDistributions: petri_net

# The same delay the rest of the tutorial lowers: Gamma(3, 1.5), an exact
# three-compartment Erlang chain.
d = Gamma(3.0, 1.5)
built = petri_net(d)

println("places:      ", snames(built.petri_net))
println("transitions: ", tnames(built.petri_net))
println("rates:       ", sort(collect(built.rates), by = first))
println("u0:          ", sort(collect(built.u0), by = first))

# AlgebraicPetri's own mass-action vectorfield, evaluated at t = 0. All the
# mass starts in the first compartment, so it drains into the second at the
# chain's per-stage rate and nothing else has moved yet.
f! = vectorfield(built.petri_net)
du = Dict(k => 0.0 for k in keys(built.u0))
f!(du, built.u0, built.rates, 0.0)
println("du at t = 0: ", sort(collect(du), by = first))

# A trajectory through the vectorfield, so the calling tutorial can plot it
# alongside the other backends'. This environment has no ODE solver (only
# AlgebraicPetri and Distributions, kept minimal to dodge the Catalyst version
# clash — see the module header), so a plain fixed-step RK4 over the
# `vectorfield` closure is enough: the generator is linear, so RK4 at a small
# step is accurate well past plotting resolution.
species_names = snames(built.petri_net)

function deriv(u::Vector{Float64})
    udict = Dict(species_names[i] => u[i] for i in eachindex(species_names))
    dudict = Dict(n => 0.0 for n in species_names)
    f!(dudict, udict, built.rates, 0.0)
    return [dudict[n] for n in species_names]
end

function rk4_step(u::Vector{Float64}, dt::Float64)
    k1 = deriv(u)
    k2 = deriv(u .+ (dt / 2) .* k1)
    k3 = deriv(u .+ (dt / 2) .* k2)
    k4 = deriv(u .+ dt .* k3)
    return u .+ (dt / 6) .* (k1 .+ 2 .* k2 .+ 2 .* k3 .+ k4)
end

function print_trajectory(; dt::Float64 = 0.01, print_every::Int = 25)
    tspan = 0.0:dt:15.0                  # print_every * dt = 0.25 time units
    u = [built.u0[n] for n in species_names]
    for (i, t) in enumerate(tspan)
        if (i - 1) % print_every == 0
            for (n, v) in zip(species_names, u)
                println("TRAJ,", t, ",", n, ",", v)
            end
        end
        t == last(tspan) && break
        u = rk4_step(u, dt)
    end
    return nothing
end

print_trajectory()

```

And its real output, from a subprocess against that isolated environment. A non-zero exit fails the docs build with the subprocess's own error, so a broken demo cannot silently print nothing.

```julia
function run_captured(cmd)
    out, err = IOBuffer(), IOBuffer()
    proc = run(pipeline(ignorestatus(cmd); stdout = out, stderr = err))
    success(proc) ||
        error("subprocess failed with:\n", String(take!(err)))
    return String(take!(out))
end

setup = `$(Base.julia_cmd()) --project=$petri_env -e "using Pkg; Pkg.instantiate()"`
demo = `$(Base.julia_cmd()) --project=$petri_env $petri_script`

demo_output = run_captured(demo)
demo_lines = split(demo_output, '\n')
traj_lines = filter(l -> startswith(l, "TRAJ,"), demo_lines)
print(join(filter(l -> !startswith(l, "TRAJ,"), demo_lines), '\n'))
```

```
places:      [:state1, :state2, :state3, :state4]
transitions: [:state1_state2, :state2_state3, :state3_state4]
rates:       [:state1_state2 => 0.6666666666666666, :state2_state3 => 0.6666666666666666, :state3_state4 => 0.6666666666666666]
u0:          [:state1 => 1.0, :state2 => 0.0, :state3 => 0.0, :state4 => 0.0]
du at t = 0: [:state1 => -0.6666666666666666, :state2 => 0.6666666666666666, :state3 => 0.0, :state4 => 0.0]

```

The transitions are the chain's interior hops plus its exit, the rates are all the same per-stage rate `1/1.5`, and `du` at time zero shows the mass draining out of the first compartment into the second — the same generator the ODE and jump backends read, in Petri-net clothing.

## The vectorfield reproduces the same trajectory

The demo script also integrates `vectorfield(built.petri_net)` forward (a plain fixed-step RK4, since the isolated environment carries no ODE solver of its own — see the demo source above) and prints the result as `TRAJ` rows, parsed back here into a `DataFrame` for plotting.

```julia
traj_df = reduce(
    vcat,
    let parts = split(line, ',')
        DataFrame(
            t = parse(Float64, parts[2]), place = parts[3],
            value = parse(Float64, parts[4])
        )
    end
        for line in traj_lines
)

places_by_order = sort(
    unique(traj_df.place);
    by = s -> parse(Int, replace(s, "state" => ""))
)
absorbed = places_by_order[end]
traj_df.label = [p == absorbed ? "absorbed" : p for p in traj_df.place]

draw(
    data(traj_df) *
        mapping(:t, :value, color = :label) *
        visual(Lines, linewidth = 2);
    axis = (xlabel = "Time", ylabel = "Occupancy probability")
)
```

The absorbed place is the Petri net's own view of the CDF: plotting it against the exact `Gamma(3, 1.5)` CDF is the same faithfulness check the ODE page makes, reached through the mass-action vectorfield instead of the linear Kolmogorov ODE.

```julia
absorbed_df = @rsubset(traj_df, :place == absorbed)
cdf_df = vcat(
    DataFrame(
        t = absorbed_df.t, value = absorbed_df.value,
        kind = "Absorbed mass (Petri vectorfield)"
    ),
    DataFrame(
        t = absorbed_df.t, value = cdf.(d, absorbed_df.t),
        kind = "Exact Gamma CDF"
    )
)
draw(
    data(cdf_df) *
        mapping(:t, :value, color = :kind, linestyle = :kind) *
        visual(Lines, linewidth = 2);
    axis = (xlabel = "Time", ylabel = "Probability")
)
```
