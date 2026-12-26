struct Var
    comp::Symbol
    var::Symbol
end

const XMLDocT = typeof(XMLDocument())
const XMLNodeT = typeof(ElementNode("cellml"))

struct Component
    name::Symbol
    node::XMLNodeT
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

mutable struct Document
    path::String
    xmls::Vector{XMLDocT}
    comps::Vector{Component}
    conns::Vector{Connection}
    iv::Dict{Symbol, Symbol}
    groups::Dict{Var, Set{Var}}
    groups_computed::Bool
    init_vars::Dict{Var, Float64}
    init_syms::Dict{Var, Var}
    init_computed::Bool
end

function Document(
        path::AbstractString,
        xmls::Vector{XMLDocT},
        comps::Vector{Component},
        conns::Vector{Connection}
    )
    return Document(
        String(path), xmls, comps, conns,
        Dict{Symbol, Symbol}(),
        Dict{Var, Set{Var}}(), false,
        Dict{Var, Float64}(), Dict{Var, Var}(), false
    )
end

function invalidate_caches!(doc::Document)
    empty!(doc.iv)
    empty!(doc.groups)
    doc.groups_computed = false
    empty!(doc.init_vars)
    empty!(doc.init_syms)
    doc.init_computed = false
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
