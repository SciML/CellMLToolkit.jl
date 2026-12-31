sym(x) = Symbol(x)

function component_dependencies(name, groups)
    deps = Set{Symbol}()
    isempty(groups) && return deps
    ns = ["x" => cellml_ns(first(groups))]
    for group in groups
        nodes = findall(".//x:component_ref[@component='$name']//x:component_ref", group, ns)
        for node in nodes
            push!(deps, sym(node["component"]))
        end
        # CellML 1.x uses the first matching encapsulation group.
        !isempty(nodes) && group.name == "group" && break
    end
    return deps
end

function add_component!(doc, name, node, groups = ())
    comp = Component(name, node, component_dependencies(name, groups))
    push!(doc.comps, comp)
    return comp
end

function add_connection!(doc, c1, c2, vars)
    conn = Connection(c1, c2, vars)
    push!(doc.conns, conn)
    return conn
end

"""
    load_cellml loads a CellML file and populates a Document structures with
    the components and connections.

    If resolve = true, load_cellml also resolve the imported components.
"""
function load_cellml(path; resolve = true)
    xml = readxml(path)
    doc = Document(path, [xml], Component[], Connection[])
    groups = encapsulation_groups(xml)

    for c in list_components(xml)
        add_component!(doc, sym(c["name"]), c, groups)
    end

    for conn in list_connections(xml)
        c1, c2 = sym.(components_of(get_connection_component(conn)))
        vars = [
            make_var(c1, v1) => make_var(c2, v2)
                for (v1, v2) in variables_of.(list_connection_variables(conn))
        ]
        add_connection!(doc, c1, c2, vars)
    end

    resolve && resolve_imports!(doc, groups)

    return doc
end

"""
    find_component finds a component by name
"""
function find_component(comps::Array{Component}, name)
    i = findfirst(x -> x.name == Symbol(name), comps)
    return i == nothing ? nothing : comps[i]
end

find_component(doc::Document, name) = find_component(doc.comps, name)

# implicit_name(sym) = Symbol("$(string(sym))_$(randstring(6))")
implicit_name(sym) = Symbol("$(string(sym))")

"""
    resolve_imports recursively resolves the imported components of doc.
"""
function resolve_imports!(doc::Document, groups)
    for ϵ in list_imports(doc)  # εισαγωγή == import
        href = ϵ["xlink:href"]
        @info "importing $href"
        path = joinpath(splitdir(doc.path)[1], href)
        child = load_cellml(path)
        append!(doc.xmls, child.xmls)

        L = Dict{Symbol, Symbol}()      # L keeps the import names of components
        D = Set{Symbol}()               # D is the set of imported dependencies
        C = Set{Symbol}()

        # first, import explicitly imported component
        for σ in list_import_components(ϵ)  # συστατικό == component
            old_name = sym(σ["component_ref"])
            new_name = sym(σ["name"])
            old_comp = find_component(child, old_name)

            add_component!(doc, new_name, old_comp.node, groups)

            D = D ∪ old_comp.deps
            L[old_name] = new_name
            push!(C, old_name)
        end

        # second, import implicit dependencies from encapsulation
        for old_name in D
            if old_name ∉ C
                old_comp = find_component(child, old_name)
                new_name = implicit_name(old_name) # generates a name with a random suffix to prevent name collision
                add_component!(doc, new_name, old_comp.node)
                L[old_name] = new_name
            end
        end

        # third, we also need to import connections from the child CellML file
        for conn in connections(child)
            c1, c2 = components(conn)
            if haskey(L, c1) && haskey(L, c2)
                d1, d2 = L[c1], L[c2]
                vars = [Var(d1, v1.var) => Var(d2, v2.var) for (v1, v2) in conn.vars]
                add_connection!(doc, d1, d2, vars)
            end
        end
    end
    return
end
