module LoweredDistributionsReverseDiffExt

import LoweredDistributions: _dense
using ReverseDiff: ReverseDiff

# `hcat` and `vcat` of tracked scalars record one tape node, which an
# `Array{<:TrackedReal}` of mixed origin types cannot do under broadcasting.
_dense(A::ReverseDiff.TrackedArray{<:Any, <:Any, 1}) = A
_dense(A::ReverseDiff.TrackedArray{<:Any, <:Any, 2}) = A
_dense(v::AbstractVector{<:ReverseDiff.TrackedReal}) = vcat(v...)
function _dense(A::AbstractMatrix{<:ReverseDiff.TrackedReal})
    return reduce(hcat, (vcat(c...) for c in eachcol(A)))
end

end # module
