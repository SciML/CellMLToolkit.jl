using CellMLToolkit, ModelingToolkit, Test

@testset "Precompile workload API" begin
    model_path = joinpath(pkgdir(CellMLToolkit), "models", "lorenz.cellml.xml")
    model = CellModel(model_path)
    problem = ModelingToolkit.ODEProblem(model, (0.0, 1.0))
    @test isconcretetype(CellModel)
    @test problem.f.sys === getsys(model)
    @test !isempty(list_states(model))
    @test !isempty(list_params(model))

    params = list_params(model)
    states = list_states(model)
    explicit_problem = ModelingToolkit.ODEProblem(model, (0.0, 1.0); p = params, u0 = states)
    @test problem.u0 == explicit_problem.u0
    @test problem.p == explicit_problem.p

    orig_param = last(first(params))
    orig_state = last(first(states))
    update_list!(params, Symbol(first(first(params))), orig_param + 1.0)
    update_list!(states, Symbol(first(first(states))), orig_state + 1.0)
    @test last(first(list_params(model))) == orig_param
    @test last(first(list_states(model))) == orig_state
end
