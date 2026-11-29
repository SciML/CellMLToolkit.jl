using CellMLToolkit
using ModelingToolkit: ODEProblem
using Test

@testset "CellML overrides" begin
    model_path = joinpath(pkgdir(CellMLToolkit), "models", "lorenz.cellml.xml")
    model = CellModel(model_path)

    @testset "Numeric storage" begin
        precise = big"2.000000000000000000000000000000001"
        @testset "$list_entries" for list_entries in (list_params, list_states)
            @testset "$(typeof(value))" for value in (precise, 2 + im)
                entries = list_entries(model)
                key = Symbol(first(first(entries)))
                update_list!(entries, key, value)
                stored = last(first(entries))
                @test stored == value
                @test typeof(stored) === typeof(value)
            end
        end
    end

    @testset "Symbolic parameter override" begin
        params = list_params(model)
        sigma = first(only(entry for entry in params if Symbol(first(entry)) === :main₊sigma))
        update_list!(params, :main₊rho, sigma)
        problem = ODEProblem(model, (0.0, 1.0); p = last.(params))
        @test problem.ps[:main₊rho] == 10.0
    end

    @testset "Reordered keyword assignments" begin
        params = circshift(list_params(model), 1)
        states = circshift(list_states(model), 1)
        x = first(only(entry for entry in states if startswith(string(first(entry)), "main₊x(")))
        update_list!(params, :main₊rho, 27.0)
        update_list!(states, Symbol(x), 2 + im)
        problem = ODEProblem(model, (0.0, 1.0); p = params, u0 = states)
        @test problem.ps[:main₊rho] == 27.0
        @test problem[:main₊x] == 2 + im
    end
end
