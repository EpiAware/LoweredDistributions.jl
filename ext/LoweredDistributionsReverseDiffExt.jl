module LoweredDistributionsReverseDiffExt

# Put the ChainRules rules for the matrix exponentials on ReverseDiff's tape,
# so a compiled tape records one rule call and not the value-dependent
# scaling-and-squaring loop.

# `import`, not `using`: the macro below adds methods to these functions.
import LoweredDistributions: _matrix_exp, _matrix_expm1, _dense
using ReverseDiff: ReverseDiff, @grad_from_chainrules

@grad_from_chainrules _matrix_exp(A::ReverseDiff.TrackedArray)
@grad_from_chainrules _matrix_expm1(A::ReverseDiff.TrackedArray)

# `hcat` and `vcat` of tracked scalars record one tape node, which an
# `Array{<:TrackedReal}` of mixed origin types cannot do under broadcasting.
_dense(A::ReverseDiff.TrackedArray{<:Any, <:Any, 1}) = A
_dense(A::ReverseDiff.TrackedArray{<:Any, <:Any, 2}) = A
_dense(v::AbstractVector{<:ReverseDiff.TrackedReal}) = vcat(v...)
function _dense(A::AbstractMatrix{<:ReverseDiff.TrackedReal})
    return reduce(hcat, (vcat(c...) for c in eachcol(A)))
end

end # module
