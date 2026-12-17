module LoweredDistributionsChainRulesCoreExt

# Derivative rules for the matrix exponentials the lowering is built on.
# Generic tracing differentiates the scaling-and-squaring loop, whose step
# count and convergence test depend on the values, so a compiled ReverseDiff
# tape and the other reverse-mode backends fail or crawl on it.
# The rule differentiates the exponential itself and never touches the loop.

import ChainRulesCore: frule, rrule
using ChainRulesCore: NoTangent, unthunk
using LoweredDistributions: _matrix_exp, _matrix_expm1, _exp_frechet

# `expm1(A) = exp(A) - I` has the same derivative as `exp(A)`.
for f in (:_matrix_exp, :_matrix_expm1)
    @eval begin
        function rrule(::typeof($f), A::AbstractMatrix{<:Real})
            Y = $f(A)
            pullback(Ybar) = (NoTangent(), _exp_frechet(A', unthunk(Ybar)))
            return Y, pullback
        end

        function frule(
                (_, dA)::Tuple{Any, Any}, ::typeof($f),
                A::AbstractMatrix{<:Real}
            )
            return $f(A), _exp_frechet(A, unthunk(dA))
        end
    end
end

end # module
