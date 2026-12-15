module LoweredDistributionsMooncakeExt

# Lift the ChainRules rules for the matrix exponentials into Mooncake, so
# Mooncake calls them and does not trace the scaling-and-squaring loop.

using LoweredDistributions: _matrix_exp, _matrix_expm1
using Mooncake: Mooncake

Mooncake.@from_chainrules Mooncake.DefaultCtx Tuple{
    typeof(_matrix_exp), Matrix{Float64},
}
Mooncake.@from_chainrules Mooncake.DefaultCtx Tuple{
    typeof(_matrix_expm1), Matrix{Float64},
}

end # module
