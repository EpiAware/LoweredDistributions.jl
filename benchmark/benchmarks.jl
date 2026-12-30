# PACKAGE-OWNED — scaffold writes this once and never overwrites it.
#
# Benchmark suite definition. Build a BenchmarkTools `BenchmarkGroup` named
# `SUITE`; the managed `run.jl` / `compare.jl` consume it. Put AD-gradient
# benchmarks under the `"AD gradients"` group so the comparison comment folds
# them into a compact per-(scenario x backend) matrix. Edit freely.

using BenchmarkTools
using LoweredDistributions
using LoweredDistributions: ctmc, transition_probability, reaction_system
using LoweredDistributions: ode_problem, jump_problem
using Distributions

const SUITE = BenchmarkGroup()

# Include benchmark definitions
include("src/lowering.jl")
include("src/ad_gradients.jl")
