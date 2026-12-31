using CellMLToolkit, Test

@testset "Encapsulation dependencies" begin
    for (version, encapsulation) in (
            ("1.1", "<group><relationship_ref relationship=\"encapsulation\"/>%s</group>"),
            ("2.0", "<encapsulation>%s</encapsulation>"),
        )
        refs = """
        <component_ref component="parent">
            <component_ref component="child">
                <component_ref component="grandchild"/>
            </component_ref>
        </component_ref>
        """
        mktemp() do path, io
            write(
                io, """
                <model xmlns="http://www.cellml.org/cellml/$version#" name="test">
                    <component name="parent"/>
                    <component name="child"/>
                    <component name="grandchild"/>
                    <component name="unrelated"/>
                    $(replace(encapsulation, "%s" => refs))
                </model>
                """
            )
            close(io)
            doc = CellMLToolkit.load_cellml(path)
            @test Dict(comp.name => comp.deps for comp in doc.comps) == Dict(
                :parent => Set([:child, :grandchild]),
                :child => Set([:grandchild]),
                :grandchild => Set{Symbol}(),
                :unrelated => Set{Symbol}(),
            )
        end
    end
end
