module LoweredDistributionsEnzymeExt

# Enzyme rules for the matrix exponentials. In reverse mode Enzyme calls the
# Frechet derivative instead of differentiating the scaling-and-squaring loop,
# whose step count and convergence test depend on the values. In forward mode
# Enzyme differentiates `_matrix_exp` through the loop, which is faster than
# the Frechet block exponential; only `_matrix_expm1` needs a forward rule, as
# its loop raises a runtime-activity error.

using LoweredDistributions: _matrix_exp, _matrix_expm1, _exp_frechet
using Enzyme: Enzyme, BatchDuplicated, Const, Duplicated
using Enzyme.EnzymeRules: EnzymeRules, AugmentedReturn, FwdConfig,
    RevConfigWidth, needs_primal, needs_shadow

# `expm1(A) = exp(A) - I` has the same derivative as `exp(A)`.
for f in (:_matrix_exp, :_matrix_expm1)
    @eval begin
        function EnzymeRules.augmented_primal(
                config::RevConfigWidth{1}, func::Const{typeof($f)},
                ::Type{<:Duplicated}, A::Duplicated
            )
            Y = $f(A.val)
            shadow = needs_shadow(config) ? zero(Y) : nothing
            primal = needs_primal(config) ? Y : nothing
            return AugmentedReturn(primal, shadow, (copy(A.val), shadow))
        end

        function EnzymeRules.reverse(
                config::RevConfigWidth{1}, func::Const{typeof($f)},
                ::Type{<:Duplicated}, tape, A::Duplicated
            )
            Aval, Ybar = tape
            A.dval .+= _exp_frechet(Aval', Ybar)
            fill!(Ybar, zero(eltype(Ybar)))
            return (nothing,)
        end
    end
end

function EnzymeRules.forward(
        config::FwdConfig, func::Const{typeof(_matrix_expm1)},
        ::Type{<:Duplicated}, A::Duplicated
    )
    Y = _matrix_expm1(A.val)
    dY = _exp_frechet(A.val, A.dval)
    needs_primal(config) && needs_shadow(config) && return Duplicated(Y, dY)
    needs_shadow(config) && return dY
    return needs_primal(config) ? Y : nothing
end

function EnzymeRules.forward(
        config::FwdConfig, func::Const{typeof(_matrix_expm1)},
        ::Type{<:BatchDuplicated}, A::BatchDuplicated
    )
    Y = _matrix_expm1(A.val)
    dY = map(d -> _exp_frechet(A.val, d), A.dval)
    if needs_primal(config) && needs_shadow(config)
        return BatchDuplicated(Y, dY)
    end
    needs_shadow(config) && return dY
    return needs_primal(config) ? Y : nothing
end

end # module
