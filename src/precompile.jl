# Compile lowering a delay and reading the lowered law, so the first call in a
# new session is quick.

@setup_workload begin
    @compile_workload begin
        for delay in (Gamma(2.0, 1.0), Gamma(0.5, 2.0), Exponential(1.0))
            phases = PhaseType(lower(delay))
            law = PhaseTypeDist(phases, 1.0)
            for f in (Distributions.logpdf, Distributions.cdf)
                f(law, 1.0)
            end
            show(IOBuffer(), MIME("text/plain"), phases)
        end
        lower(LogNormal(1.0, 0.5))
    end
end
