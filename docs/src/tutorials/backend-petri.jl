md"""
# [AlgebraicPetri: the Petri-net view](@id backend-petri)

`petri_net` returns a `LabelledPetriNet` alongside the name-indexed rate and initial-condition `Dict`s that AlgebraicPetri's own `vectorfield` needs (it indexes by species and transition name, not by position).
It starts from the same `Gamma(3, 1.5)` lowering as the other backends — see [Lowering a distribution to a dynamical system](@ref lowering-backends).

AlgebraicPetri needs an older Catalyst than the other pages here, so the code below runs in an environment of its own, `test/algebraic_petri`.
"""

using LoweredDistributions #hide
using CairoMakie
using AlgebraOfGraphics
using DataFramesMeta

CairoMakie.activate!(type = "png", px_per_unit = 2)
set_theme!(theme_latexfonts(); fontsize = 14)

root = pkgdir(LoweredDistributions) #hide
petri_env = joinpath(root, "test", "algebraic_petri") #hide
petri_script = joinpath(root, "docs", "algebraic_petri", "demo.jl") #hide
function run_captured(cmd) #hide
    out, err = IOBuffer(), IOBuffer() #hide
    proc = run(pipeline(ignorestatus(cmd); stdout = out, stderr = err)) #hide
    success(proc) || #hide
        error("subprocess failed with:\n", String(take!(err))) #hide
    return String(take!(out)) #hide
end #hide
setup = "using Pkg; Pkg.instantiate()" #hide
run_captured(`$(Base.julia_cmd()) --project=$petri_env -e $setup`) #hide
demo = run_captured(`$(Base.julia_cmd()) --project=$petri_env $petri_script`) #hide
demo_lines = split(demo, '\n') #hide
is_path(line) = startswith(line, "TRAJ,") #hide
traj_lines = filter(is_path, demo_lines) #hide
source = read(petri_script, String) #hide
from = last(findfirst("\nusing", source)) - 4 #hide
petri_code = source[from:(first(findfirst("\n# A path", source)) - 1)] #hide
nothing #hide

# ## Build the net

print(petri_code) #hide

# It prints:

print(join(filter(!is_path, demo_lines), '\n')) #hide

md"""
The transitions are the chain's interior hops plus its exit, the rates are all the same per-stage rate `1/1.5`, and `du` at time zero shows the mass draining out of the first compartment into the second — the same generator the ODE and jump backends read, in Petri-net clothing.

## People in each place over time

The solution of `vectorfield(built.petri_net)` from time zero is the share of people in each place.
The table `path` holds it, with a row for each time and place.
"""

path = reduce( #hide
    vcat, #hide
    let parts = split(line, ',') #hide
        DataFrame( #hide
            t = parse(Float64, parts[2]), place = parts[3], #hide
            value = parse(Float64, parts[4]) #hide
        ) #hide
    end #hide
        for line in traj_lines #hide
) #hide
places_by_order = sort( #hide
    unique(path.place); #hide
    by = s -> parse(Int, replace(s, "state" => "")) #hide
) #hide
absorbed = places_by_order[end] #hide
path.label = [p == absorbed ? "absorbed" : p for p in path.place] #hide
draw(
    data(path) *
        mapping(:t, :value, color = :label) *
        visual(Lines, linewidth = 2);
    axis = (xlabel = "Time", ylabel = "Occupancy probability")
)

# The absorbed place is the share who have finished the delay, so its curve is the cdf of the delay.
