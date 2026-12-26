struct Var
    comp::Symbol
    var::Symbol
end

struct Component{N}
    name::Symbol
    node::N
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

mutable struct Document{D, N}
    path::String
    xmls::Vector{D}
    comps::Vector{Component{N}}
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
        xmls::Vector{D},
        comps::Vector{Component{N}},
        conns::Vector{Connection}
    ) where {D, N}
    return Document{D, N}(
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
struct CellModel{Doc <: Document}
    doc::Doc
    sys::System
end
