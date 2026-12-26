struct Var
    comp::Symbol
    var::Symbol
end

struct Component
    name::Symbol
    node::EzXML.Node
    deps::Set{Symbol}
end

nameof(comp::Component) = comp.name

struct Connection
    comp_1::Symbol
    comp_2::Symbol
    vars::Vector{Pair{Var, Var}}
end

components(conn::Connection) = (conn.comp_1, conn.comp_2)
variables(conn::Connection) = conn.vars

struct Document
    path::String
    xmls::Vector{EzXML.Document}
    comps::Vector{Component}
    conns::Vector{Connection}
    iv::Dict{Symbol, Symbol}
    groups::Dict{Var, Set{Var}}
    groups_computed::Base.RefValue{Bool}
    init_vars::Dict{Var, Float64}
    init_syms::Dict{Var, Var}
    init_computed::Base.RefValue{Bool}
end

function Document(
        path::AbstractString,
        xmls::Vector{EzXML.Document},
        comps::Vector{Component},
        conns::Vector{Connection}
    )
    return Document(
        String(path), xmls, comps, conns,
        Dict{Symbol, Symbol}(),
        Dict{Var, Set{Var}}(), Ref(false),
        Dict{Var, Float64}(), Dict{Var, Var}(), Ref(false)
    )
end

function invalidate_caches!(doc::Document)
    empty!(doc.iv)
    empty!(doc.groups)
    doc.groups_computed[] = false
    empty!(doc.init_vars)
    empty!(doc.init_syms)
    doc.init_computed[] = false
    return nothing
end

components(doc::Document) = doc.comps
connections(doc::Document) = doc.conns

"""
    CellModel

Parsed CellML model and generated ModelingToolkit system.

# Fields

  - `doc`: Parsed CellML document metadata.
  - `sys`: ModelingToolkit system generated from the CellML components.
"""
struct CellModel
    doc::Document
    sys::System
end
