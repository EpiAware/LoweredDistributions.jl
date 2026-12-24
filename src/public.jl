# Public API declarations for Julia 1.11+ (public but not exported).

# The distribution-lowering abstract-type hierarchy. `AbstractLowering` is the
# root every lowered representation subtypes; `AbstractChainTrick` is the
# phase-type branch (`ErlangChain`, `Coxian`, `PhaseType`). The
# Catalyst/SciMLBase/AlgebraicPetri/JumpProcesses weak-dependency extensions,
# and any downstream package building its own lowering, dispatch on these, but
# the exported surface stays to the concrete, user-facing names.
public AbstractLowering, AbstractChainTrick

# The lowering target for the deterministic, expected-value form. Not exported:
# `Expectation` is a generic name. Other packages add `lower(x, Expectation)`.
public Expectation

# The refit verbs. Not exported: `parameters` clashes with
# ModelingToolkitBase's. Callers qualify.
public with_parameters, parameters

# The accessors, solvers and backend bridges. Not exported: each is a short,
# generic name (`final_size`, `ctmc`, `ode_problem`) that can clash on `using`
# with another epi package, and the types above carry the main job. Callers
# qualify or import them by name.
public compartment_stages, subgenerator, initial_distribution
public ctmc, transition_probability, state_index, absorption_probability
public lowering_to_distribution, final_size
public BranchingCTMC
public PiecewiseMatrixExponential
public linear_chain_reactions, linear_chain_rates, reaction_system
public next_generation_matrices
public ode_problem, petri_net, jump_problem
