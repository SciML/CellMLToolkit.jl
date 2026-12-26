const mathml_ns = "http://www.w3.org/1998/Math/MathML"
cellml_ns(xml) = namespace(nodeof(xml))

create_var(x) = unwrap((@variables $x)[1])
create_var(x, iv) = unwrap((@variables $x(iv))[1])

function create_param(x)::Num
    y = Symbol(x)
    return first(@parameters $y)
end

to_symbol(x::Symbol) = x
to_symbol(x::AbstractString) = Symbol(x)
to_symbol(x::EzXML.Node) = Symbol(x["name"])
to_symbol(comp::Component) = comp.name

"""
    find_iv finds the unique independent variable
"""
find_iv(doc::Document) = infer_iv(doc)[:β]

function find_iv(doc::Document, comp)
    d = infer_iv(doc)
    return get(d, to_symbol(comp), d[:β])
end

get_ivₚ(doc::Document) = create_param(find_iv(doc))

function find_components_iv(doc::Document)
    dv = Dict{Symbol, Symbol}()
    nv = Symbol[]

    for comp in components(doc)
        nodes = list_component_bvar(comp)
        ivs = unique(strip.(nodecontent.(nodes)))
        sym = to_symbol(comp)

        if length(ivs) == 1
            dv[sym] = Symbol(ivs[1])
        elseif length(ivs) == 0
            push!(nv, sym)
        else
            error("component $sym has more than two independent variables")
        end
    end
    return dv, nv
end

function infer_iv(doc::Document)
    isempty(doc.iv) || return doc.iv

    # phase 1, find direct component ivs
    dv, dn = find_components_iv(doc)
    syms = unique(collect(values(dv)))

    if isempty(syms)
        error("no independent variable is inferred")
    end

    if isempty(dn) && length(syms) == 1
        doc.iv[:β] = syms[1]
        return doc.iv
    end

    groups = find_equivalence_groups(doc)
    V = Set{Var}()
    for (k, v) in dv
        union!(V, groups[Var(k, v)])
    end
    syms = unique([v.var for v in V])

    if length(syms) == 1
        doc.iv[:β] = syms[1]
        return doc.iv
    end

    @warn "more than one name is identified for the independent variable. It is changed to :τ."

    doc.iv[:β] = :τ
    for v in V
        doc.iv[v.comp] = v.var
    end
    return doc.iv
end

###############################################################################

make_var(c, v) = Var(to_symbol(c), to_symbol(v))

names_to_varset(comp, l) = Set{Var}(make_var(comp, x) for x in l)

"""
    list_component_lhs returns a set of Var composed of all variables in component
    comp that occur on the left-hand-side of an ODE or algebraic equation
"""
function list_component_lhs(comp)
    nodes = findall("./y:math/y:apply", nodeof(comp), MATHML_NS_PAIR)
    lhs = Set{Var}()
    csym = to_symbol(comp)
    for n in nodes
        e = elements(n)
        if e[1].name == "eq"
            if e[2].name == "apply"
                h = elements(e[2])
                if h[1].name == "diff" && h[3].name == "ci"
                    push!(lhs, Var(csym, Symbol(strip(nodecontent(h[3])))))
                end
            elseif e[2].name == "ci"
                push!(lhs, Var(csym, Symbol(strip(nodecontent(e[2])))))
            end
        end
    end
    return lhs
end

"""
    list_all_lhs returns a set of Var composed of all variables anywhere in
    the doc document that occur on the left-hand-side of an ODE or algebraic equation
"""
function list_all_lhs(doc::Document)
    lhs = Set{Var}()
    for c in components(doc)
        union!(lhs, list_component_lhs(c))
    end
    return lhs
end

"""
    find_equivalence_groups categorizes all the variables in the doc document
    based on the connections into equivalence groups
    it returns a Dictionary of Var to groups (Set of Vars)
"""
function find_equivalence_groups(doc::Document)
    doc.groups_computed[] && return doc.groups
    groups = doc.groups
    empty!(groups)

    # phase 1: each variable belongs to only one set composed of the variable itself
    for c in components(doc)
        for v in list_component_variables(c)
            u = make_var(c, v)
            groups[u] = Set{Var}((u,))
        end
    end

    # phase 2: equivalence groups (sets) are merged according to the connections
    for conn in connections(doc)
        for (u1, u2) in variables(conn)
            s = groups[u1] ∪ groups[u2]
            for x in s
                groups[x] = s
            end
        end
    end

    doc.groups_computed[] = true
    return groups
end

"""
    classify_variables divides all the variables in the doc document into
    two categorizes and returns a Dict from Var to Bool:
        true: Var is a left-hand-side variable
        false: Var is not a left-hand-side variable (should be a parameter)
"""
function classify_variables(doc::Document)
    groups = find_equivalence_groups(doc)
    lhs = list_all_lhs(doc)
    class = Dict{Var, Bool}()

    for g in groups
        n = length(last(g) ∩ lhs)
        if n > 1
            error("Equivalence group $g has more than one initial_value: $(last(g) ∩ lhs)")
        end
        class[first(g)] = (n == 1)
    end
    return class
end

"""
    translate_connections translates the list of MathML connections to
    a list of ModelingToolkit equations
"""
function translate_connections(doc::Document, systems::Dict{Symbol, System}, class::Dict{Var, Bool})
    a = Equation[]
    for conn in connections(doc)
        for (u1, u2) in variables(conn)
            if class[u1] && class[u2]
                var1 = getproperty(systems[u1.comp], u1.var)
                var2 = getproperty(systems[u2.comp], u2.var)
                push!(a, var1 ~ var2)
            end
        end
    end
    return a
end

function build_component_substitutions(doc::Document, comp::Component, class::Dict{Var, Bool}, ivₚ)
    uiv = unwrap(ivₚ)
    T = typeof(uiv)
    ivₘ = find_iv(doc, comp)
    csym = to_symbol(comp)

    sub_dict = Dict{T, T}()
    states = T[]
    ps = T[]

    for v in list_component_variables(comp)
        x = to_symbol(v)
        if class[Var(csym, x)]
            st = create_var(x, ivₚ)::T
            sub_dict[create_var(x)::T] = st
            push!(states, st)
        elseif !isequal(x, ivₘ)
            pm = unwrap(create_param(x))::T
            sub_dict[create_var(x)::T] = pm
            push!(ps, pm)
        end
    end
    sub_dict[create_var(ivₘ)::T] = uiv

    return sub_dict, states, ps
end

function remove_rhs_diff(eqs::Vector{Equation}, ::Type{T}) where {T}
    d = Dict{T, Any}()
    for eq in eqs
        if operation(eq.lhs) isa Differential
            d[eq.lhs::T] = eq.rhs
        end
    end
    return d
end

function post_substitution(doc::Document, systems::Dict{Symbol, System}, ivₚ = get_ivₚ(doc))
    iv = find_iv(doc)
    uiv = unwrap(ivₚ)
    T = typeof(uiv)
    d = Dict{T, T}()
    for s in keys(systems)
        d[unwrap(create_param(string(s) * "₊" * string(iv)))::T] = uiv
    end
    return d
end

##############################################################################

function _substitute_expr(expr, d::AbstractDict)
    result = substitute(expr, d)
    # SymbolicUtils 4 doesn't descend into Differential arguments,
    # so manually substitute inside them
    if SymbolicUtils.iscall(result) && operation(result) isa Differential
        diff_op = operation(result)
        args = SymbolicUtils.arguments(result)
        new_args = [substitute(a, d) for a in args]
        result = diff_op(new_args...)
    end
    return result
end

function substitute_eqs(eqs::Vector{Equation}, d::AbstractDict)
    return Equation[_substitute_expr(eq.lhs, d) ~ _substitute_expr(eq.rhs, d) for eq in eqs]
end

substitute_eqs(eqs::Vector{Equation}, s) = substitute_eqs(eqs, Dict(s))

"""
    process_components is the main entry point
    it processes an doc document and returns a merged System

    use simplify=false only for debugging purposes!
"""
function process_components(doc::Document; simplify::Bool = true)
    extract_mathml.(doc.xmls)     # this is called here for the side-effect of disambiguiting equals
    infer_iv(doc)

    ivₚ = get_ivₚ(doc)
    class = classify_variables(doc)
    systems = subsystems(doc, class, ivₚ)
    post_sub = post_substitution(doc, systems, ivₚ)

    sys = System(
        translate_connections(doc, systems, class),
        ivₚ,
        systems = collect(values(systems)),
        name = gensym(:cellml)
    )

    if simplify
        sys = mtkcompile(sys)
        @set! sys.eqs = substitute_eqs(equations(sys), post_sub)

        # Defaults need to be set after simplifying as otherwise parameters and
        # states for which no defaults are available may still be present in
        # the system
        @set! sys.initial_conditions = merge(
            Dict{Any, Any}(initial_conditions(sys)),
            Dict{Any, Any}(find_list_value(doc, vcat(parameters(sys), unknowns(sys)), guesses(sys)))
        )
    end

    return sys
end

"""
    subsystems returns a Dict of the subsystems (keys are Symbols), each one
    based on one CellML component of the doc document.

    class is the output of classify_variables
"""
function subsystems(doc::Document, class::Dict{Var, Bool}, ivₚ = get_ivₚ(doc))
    return Dict{Symbol, System}(
        to_symbol(comp) => process_component(doc, comp, class, ivₚ)
            for comp in components(doc)
    )
end

"""
    process_component converts a single CellML component to an System

    comp in the name of the component
    class is the output of classify_variables
"""
function process_component(doc::Document, comp::Component, class::Dict{Var, Bool}, ivₚ = get_ivₚ(doc))
    math = list_component_math(comp)
    sub_dict, states, ps = build_component_substitutions(doc, comp, class, ivₚ)
    T = eltype(states)

    if isempty(math)
        eqs = Equation[]
    else
        eqs = Equation[]
        for m in math
            parsed = parse_node(m)
            if parsed isa AbstractVector
                for eq in parsed
                    push!(eqs, eq::Equation)
                end
            else
                push!(eqs, parsed::Equation)
            end
        end
        eqs = substitute_eqs(eqs, sub_dict)
        sub_rhs_dict = remove_rhs_diff(eqs, T)
        if !isempty(sub_rhs_dict)
            eqs = Equation[eq.lhs ~ substitute(eq.rhs, sub_rhs_dict) for eq in eqs]
        end
    end

    return System(eqs, ivₚ, states, ps; name = to_symbol(comp))
end

###############################################################################

function collect_initiated_values(doc::Document)
    doc.init_computed[] && return doc.init_vars, doc.init_syms
    vars = doc.init_vars
    syms = doc.init_syms
    empty!(vars)
    empty!(syms)

    for comp in components(doc)
        csym = to_symbol(comp)
        for v in list_initiated_variables(comp)
            raw = strip(v["initial_value"])
            parsed = tryparse(Float64, raw)
            if parsed !== nothing
                vars[Var(csym, to_symbol(v))] = parsed
            else
                val = Meta.parse(raw)
                if val isa Symbol
                    syms[Var(csym, to_symbol(v))] = Var(csym, val)
                else
                    vars[Var(csym, to_symbol(v))] = Float64(val)
                end
            end
        end
    end
    doc.init_computed[] = true
    return vars, syms
end

function split_sym(sym)
    # remove dependency, e.g., (time) from the end
    s = replace(string(sym), r"\([^\)]*\)" => "")
    parts = split(s, "₊")
    return Var(Symbol(parts[1]), Symbol(parts[2]))
end

find_sys_p(doc::Document, sys) = find_list_value(doc, parameters(sys), guesses(sys))
find_sys_u0(doc::Document, sys) = find_list_value(doc, unknowns(sys), guesses(sys))

function find_list_value(doc::Document, names, source_map = nothing)
    vars, syms = collect_initiated_values(doc)
    groups = find_equivalence_groups(doc)

    vals = Pair[]
    sizehint!(vals, length(names))

    for x in names
        source = isnothing(source_map) ? x : get(source_map, x, x)
        u = split_sym(source)
        u = get(syms, u, u)
        found = false
        for candidate in groups[u]
            if haskey(vars, candidate)
                push!(vals, x => vars[candidate])
                found = true
                break
            end
        end
        found || error("value of $x is not found")
    end
    return vals
end
