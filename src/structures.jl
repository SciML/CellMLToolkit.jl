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
end

function Document(
        path::AbstractString,
        xmls::Vector{EzXML.Document},
        comps::Vector{Component},
        conns::Vector{Connection}
    )
    return Document(String(path), xmls, comps, conns)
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
