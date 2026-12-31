using CellMLToolkit
using Documenter

cp("./docs/Manifest.toml", "./docs/src/assets/Manifest.toml", force = true)
cp("./docs/Project.toml", "./docs/src/assets/Project.toml", force = true)

mathengine = MathJax3(
    Dict(
        :loader => Dict("load" => ["[tex]/require", "[tex]/mathtools"]),
        :tex => Dict(
            "inlineMath" => [["\$", "\$"], ["\\(", "\\)"]],
            "packages" => [
                "base",
                "ams",
                "autoload",
                "mathtools",
                "require",
            ]
        )
    )
)

makedocs(
    sitename = "CellMLToolkit.jl",
    authors = "Chris Rackauckas",
    modules = [CellMLToolkit],
    clean = true, doctest = true, checkdocs = :exports, linkcheck = true,
    linkcheck_ignore = [
        "https://journals.physiology.org/doi/full/10.1152/ajpheart.00794.2003",
        "https://models.physiomeproject.org/welcome",
        "https://journals.plos.org/ploscompbiol/article?id=10.1371/journal.pcbi.1002061",
    ],
    format = Documenter.HTML(;
        assets = ["assets/favicon.ico"],
        mathengine,
        canonical = "https://docs.sciml.ai/CellMLToolkit/stable/",
        prettyurls = (get(ENV, "CI", nothing) == "true")
    ),
    pages = [
        "Home" => "index.md",
        "Tutorial" => "tutorial.md",
    ]
)

deploydocs(
    repo = "github.com/SciML/CellMLToolkit.jl.git";
    push_preview = true
)
