using CellMLToolkit
using Test

@testset "CellML numeric overrides" begin
    model_path = joinpath(pkgdir(CellMLToolkit), "models", "lorenz.cellml.xml")
    model = CellModel(model_path)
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
