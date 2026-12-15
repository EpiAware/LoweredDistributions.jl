module LoweredDistributionsReverseDiffExt

# Put the ChainRules rules for the matrix exponentials on ReverseDiff's tape,
# so a compiled tape records one rule call and not the value-dependent
# scaling-and-squaring loop.

# `import`, not `using`: the macro below adds methods to these functions.
import LoweredDistributions: _matrix_exp, _matrix_expm1
using ReverseDiff: ReverseDiff, @grad_from_chainrules

@grad_from_chainrules _matrix_exp(A::ReverseDiff.TrackedArray)
@grad_from_chainrules _matrix_expm1(A::ReverseDiff.TrackedArray)

end # module
