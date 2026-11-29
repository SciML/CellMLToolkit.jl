using CellMLToolkit
using ModelingToolkit: ODEProblem
using Test

@testset "CellML overrides" begin
    model_path = joinpath(pkgdir(CellMLToolkit), "models", "lorenz.cellml.xml")
    model = CellModel(model_path)

    @testset "Public assignment lists" begin
        params = list_params(model)
        states = list_states(model)
        x = first(only(entry for entry in states if startswith(string(first(entry)), "main₊x(")))
        for entries in (params, states)
            @test count(entry -> entry isa Pair{<:Any, <:Real}, entries) == 3
            map!(entry -> Symbol(first(entry)) => last(entry), entries, entries)
            @test all(entry -> first(entry) isa Symbol, entries)
        end
        update_list!(params, :main₊rho, 31.0)
        update_list!(states, Symbol(x), 6.0)
        problem = ODEProblem(model, (0.0, 1.0); p = params, u0 = states)
        @test problem.ps[:main₊rho] == 31.0
        @test problem[:main₊x] == 6.0
    end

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

    @testset "Broad parameter pair vector" begin
        problem = ODEProblem(model, (0.0, 1.0); p = Any[:main₊rho => 29.0])
        @test problem.ps[:main₊rho] == 29.0
    end

    @testset "Broad state pair vector" begin
        problem = ODEProblem(model, (0.0, 1.0); u0 = Any[:main₊x => 4.0])
        @test problem[:main₊x] == 4.0
    end

    @testset "Keyword assignment keys" begin
        @test_throws ArgumentError("Expected a parameter key for `p`, got :main₊x") ODEProblem(
            model, (0.0, 1.0); p = [:main₊x => 3.0], u0 = Pair[]
        )
        @test_throws ArgumentError("Expected a state key for `u0`, got :main₊rho") ODEProblem(
            model, (0.0, 1.0); u0 = [:main₊rho => 30.0], p = Pair[]
        )
    end

    @testset "Canonical assignment keys" begin
        params = list_params(model)
        states = list_states(model)
        rho = first(only(entry for entry in params if Symbol(first(entry)) === :main₊rho))
        x = first(only(entry for entry in states if startswith(string(first(entry)), "main₊x(")))

        @testset "Duplicate aliases" begin
            parameter_aliases = Pair[:main₊rho => 30.0, rho => 29.0]
            for p in (parameter_aliases, reverse(parameter_aliases))
                @test_throws ArgumentError("Duplicate key $(repr(rho)) for `p`") ODEProblem(model, (0.0, 1.0); p)
            end
            state_aliases = Pair[:main₊x => 3.0, x => 4.0]
            for u0 in (state_aliases, reverse(state_aliases))
                @test_throws ArgumentError("Duplicate key $(repr(x)) for `u0`") ODEProblem(model, (0.0, 1.0); u0)
            end
            @test_throws ArgumentError("Duplicate key $(repr(x)) for `u0`") ODEProblem(
                model, (0.0, 1.0); u0 = Pair[Symbol(x) => 3.0, x => 4.0]
            )
        end

        @testset "Partial assignments" begin
            sigma = first(only(entry for entry in params if Symbol(first(entry)) === :main₊sigma))
            beta = first(only(entry for entry in params if Symbol(first(entry)) === :main₊beta))
            y = first(only(entry for entry in states if startswith(string(first(entry)), "main₊y(")))
            problem = ODEProblem(
                model, (0.0, 1.0); p = Any[:main₊rho => sigma, beta => 3.0],
                u0 = Any[Symbol(x) => 4.0, y => 5.0]
            )
            @test (problem.ps[:main₊rho], problem.ps[:main₊beta], problem.ps[:main₊sigma]) == (10.0, 3.0, 10.0)
            @test (problem[:main₊x], problem[:main₊y], problem[:main₊z]) == (4.0, 5.0, 1.0)
        end
    end

    @testset "Empty assignment vectors" begin
        for assignments in (Pair[], Any[])
            problem = ODEProblem(model, (0.0, 1.0); p = assignments, u0 = assignments)
            @test (problem.ps[:main₊rho], problem[:main₊x]) == (28.0, 1.0)
        end
        @test_throws DimensionMismatch ODEProblem(model, (0.0, 1.0); p = Float64[])
        @test_throws DimensionMismatch ODEProblem(model, (0.0, 1.0); u0 = Float64[])
    end

    @testset "Mixed positional and keyed inputs" begin
        @test_throws ArgumentError("Expected only pairs in `p` assignments") ODEProblem(
            model, (0.0, 1.0); p = Any[:main₊rho => 29.0, 27.0, 10.0]
        )
        @test_throws ArgumentError("Expected only pairs in `u0` assignments") ODEProblem(
            model, (0.0, 1.0); u0 = Any[:main₊x => 4.0, 1.0, 1.0]
        )
    end
end
