module CellMLToolkit

using ModelingToolkit: ModelingToolkit, @parameters, @variables, Differential,
    Equation, Num, ODEProblem, System,
    equations, parameters, mtkcompile,
    substitute, unknowns, initial_conditions, guesses
using ModelingToolkitBase: isparameter
using SymbolicIndexingInterface: parameter_index, variable_index
using SymbolicUtils: SymbolicUtils, operation, unwrap
using Setfield: @set!
using EzXML: EzXML, elements, namespace, nodecontent, parentnode, parsexml, readxml, root
using MathML: extract_mathml, parse_node

include("structures.jl")
include("accessors.jl")
include("components.jl")
include("import.jl")

"""
    read_cellml(path::AbstractString, tspan)

Deprecated alias for `ModelingToolkit.ODEProblem(CellModel(path), tspan)`.

Use `CellModel(path)` and `ModelingToolkit.ODEProblem(ml, tspan)` directly in
new code.

# Arguments

  - `path`: Path to a CellML XML file.
  - `tspan`: Two-element time span for the generated ODE problem.

# Returns

The `ODEProblem` constructed from the parsed CellML model.
"""
function read_cellml(path::AbstractString, tspan)
    Base.depwarn("`read_cellml` is deprecated, use `CellModel` instead.", :read_cellml)
    ml = CellModel(path)
    return ODEProblem(ml, tspan)
end

##############################################################################

export CellModel
export read_cellml
export list_params, list_states
export getsys
export update_list!

"""
    getsys(ml::CellModel)

Return the ModelingToolkit system generated for `ml`.

# Arguments

  - `ml`: A parsed CellML model.

# Returns

The `ModelingToolkit.System` generated from the CellML components in `ml`.
"""
getsys(ml::CellModel) = ml.sys

"""
    CellModel(path::AbstractString)

Read the CellML model at `path`, resolve imports, and generate a `CellModel`.

# Arguments

  - `path`: Path to a CellML XML file.

# Returns

A `CellModel` containing the parsed CellML document and generated
`ModelingToolkit.System`.

# Examples

```jldoctest; setup = :(using CellMLToolkit)
julia> model_path = joinpath(pkgdir(CellMLToolkit), "models", "lorenz.cellml.xml");

julia> model = CellModel(model_path);

julia> !isempty(list_states(model))
true
```
"""
function CellModel(path::AbstractString)
    doc = load_cellml(path)
    return CellModel(doc, process_components(doc))
end

"""
    list_params(ml::CellModel)

Return the parameter default assignments for `ml`.

The returned vector contains `parameter => value` pairs ordered to match the
parameters in `getsys(ml)`.

# Arguments

  - `ml`: A parsed CellML model.

# Returns

A vector of `parameter => value` pairs.
"""
list_params(ml::CellModel) = find_sys_p(ml.doc, ml.sys)

"""
    list_states(ml::CellModel)

Return the initial state assignments for `ml`.

The returned vector contains `state => value` pairs ordered to match the
unknowns in `getsys(ml)`.

# Arguments

  - `ml`: A parsed CellML model.

# Returns

A vector of `state => value` pairs.
"""
list_states(ml::CellModel) = find_sys_u0(ml.doc, ml.sys)

import ModelingToolkit.ODEProblem

"""
    ModelingToolkit.ODEProblem(ml::CellModel, tspan; jac = false, level = 1,
        p = last.(list_params(ml)), u0 = last.(list_states(ml)))

Construct a ModelingToolkit ODE problem from a `CellModel`.

This method extends the public `ModelingToolkit.ODEProblem` interface. Call it
through `ModelingToolkit.ODEProblem`; CellMLToolkit does not reexport that
generic function. The method preserves the CellML model's parameter and state
ordering unless `p` or `u0` is supplied.

# Arguments

  - `ml`: Parsed CellML model.
  - `tspan`: Two-element time span passed to the generated ODE problem.

# Keywords

  - `jac`: Whether to request Jacobian generation from ModelingToolkit.
  - `level`: Retained for backward compatibility and otherwise ignored.
  - `p`: Parameter assignments from `list_params(ml)` or values in the same order.
  - `u0`: Initial state assignments from `list_states(ml)` or values in the same order.

Pair keys can be the symbolic variables from those lists, their `Symbol(key)`
forms, or bare names such as `:main₊x`. Each variable can be assigned once.
Partial assignments use model defaults for omitted variables. `Pair[]` and
`Any[]` both request an empty assignment list.

# Returns

An `ODEProblem` whose system is `getsys(ml)`.

# Examples

```jldoctest; setup = :(using CellMLToolkit, ModelingToolkit)
julia> model = CellModel(joinpath(pkgdir(CellMLToolkit), "models", "lorenz.cellml.xml"));

julia> problem = ModelingToolkit.ODEProblem(model, (0.0, 1.0));

julia> problem.f.sys === getsys(model)
true
```
"""
struct _DefaultAssignments end
const _DEFAULT_ASSIGNMENTS = _DefaultAssignments()

function ODEProblem(
        ml::CellModel, tspan;
        jac = false, level = 1, p = _DEFAULT_ASSIGNMENTS,
        u0 = _DEFAULT_ASSIGNMENTS
    )
    sys = ml.sys
    state_assignments = u0 === _DEFAULT_ASSIGNMENTS ?
        list_states(ml) :
        problem_assignments(sys, unknowns(sys), u0, :u0, variable_index)
    parameter_assignments = p === _DEFAULT_ASSIGNMENTS ?
        list_params(ml) :
        problem_assignments(sys, parameters(sys), p, :p, parameter_index)
    return ODEProblem(sys, Pair[state_assignments; parameter_assignments], tspan; jac = jac)
end

function problem_assignments(sys, variables, values, keyword, index_of)
    keyed = values isa AbstractVector &&
        (eltype(values) <: Pair || (isempty(values) ? eltype(values) === Any : any(value -> value isa Pair, values)))
    keyed || return variables .=> values

    assignments = Pair{eltype(variables), Any}[]
    isempty(values) && return assignments

    index_positions = Dict{Any, Int}()
    key_positions = Dict{Any, Int}()
    for (position, variable) in pairs(variables)
        index = index_of(sys, variable)
        index === nothing || get!(index_positions, index, position)
        get!(key_positions, variable, position)
        get!(key_positions, Symbol(variable), position)
    end

    seen = Set{Int}()
    for entry in values
        entry isa Pair || throw(ArgumentError("Expected only pairs in `$keyword` assignments"))
        key, value = entry
        index = assignment_key_index(sys, unwrap(key), index_of, index_positions, key_positions)
        if index === nothing
            kind = keyword === :p ? "parameter" : "state"
            throw(ArgumentError("Expected a $kind key for `$keyword`, got $(repr(key))"))
        end
        variable = variables[index]
        index in seen && throw(ArgumentError("Duplicate key $(repr(variable)) for `$keyword`"))
        push!(seen, index)
        push!(assignments, variable => value)
    end
    return assignments
end

function assignment_key_index(sys, key, index_of, index_positions, key_positions)
    if key isa Symbol || key isa SymbolicUtils.BasicSymbolic
        index = index_of(sys, key)
        if index !== nothing
            return get(index_positions, index, nothing)
        end
    end
    return get(key_positions, key, nothing)
end

"""
    update_list!(l, sym, val)

Replace the value paired with `sym` in `l`.

# Arguments

  - `l`: Mutable vector of `variable => value` pairs, such as the output of
    `list_params` or `list_states`.
  - `sym`: Symbol identifying the variable to update.
  - `val`: Replacement value.

# Returns

The updated pair when `sym` is present in `l`; otherwise emits a warning and
returns `nothing`.
"""
function update_list!(l, sym, val)
    i = findfirst(isequal(sym), Symbol.(first.(l)))
    return if i !== nothing
        l[i] = (first(l[i]) => val)
    else
        @warn "symbol $sym not found"
    end
end

using PrecompileTools: @compile_workload, @setup_workload

@setup_workload begin
    precompile_model_path = joinpath(@__DIR__, "..", "models", "lorenz.cellml.xml")
    precompile_mathml = """
    <math xmlns="http://www.w3.org/1998/Math/MathML">
      <apply><eq/>
        <ci>y</ci>
        <apply><plus/>
          <apply><divide/><apply><exp/><ci>x</ci></apply><apply><ln/><apply><power/><ci>x</ci><cn>2.0</cn></apply></apply></apply>
          <piecewise>
            <piece>
              <cn>1.0</cn>
              <apply><and/>
                <apply><geq/><ci>x</ci><cn>0.0</cn></apply>
                <apply><leq/><apply><floor/><ci>x</ci></apply><cn>10.0</cn></apply>
              </apply>
            </piece>
            <otherwise><cn>0.0</cn></otherwise>
          </piecewise>
        </apply>
      </apply>
    </math>
    """
    @compile_workload begin
        model = CellModel(precompile_model_path)
        getsys(model)
        list_params(model)
        list_states(model)
        ModelingToolkit.ODEProblem(model, (0.0, 1.0))
        math_doc = parsexml(precompile_mathml)
        for m in extract_mathml(math_doc)
            parse_node(m)
        end
    end
end

end # module
