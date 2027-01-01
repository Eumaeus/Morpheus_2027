# Per-text profiles that filter and rank analyses.

"""
    Profile

- `dialects`: accepted dialects (0 accepts all).
- `mode`: `:filter` drops other dialects; `:rank` keeps them after accepted ones.
- `unaugmented`: allow unaugmented past tenses.
- `open_compounds`: `:always` (keep guesses, marked unattested), `:fallback` (only when nothing attested matches), or `:never`.
- `variants`: enabled surface rewrites.
- `exclude`: flags to drop, such as `:poetic`.
- `crasis_agreement`: require the second word of a crasis to agree with the article.
"""
Base.@kwdef struct Profile
    name::String = "all"
    dialects::Dialects = 0x00
    mode::Symbol = :rank
    unaugmented::Bool = true
    open_compounds::Symbol = :always
    variants::Vector{Symbol} = [:lowercase, :elision, :prodelision, :spelling, :crasis, :enclitic_suffix]
    exclude::Flags = 0x00000000
    crasis_agreement::Bool = false
    ignore_accents::Bool = false
end

const ALL_DIALECTS = Profile()

const PROFILES = Dict{String,Profile}(
    "all" => ALL_DIALECTS,
    "attic" => Profile(name="attic", dialects=D_ATTIC | D_PROSE, mode=:rank, unaugmented=false,
        exclude=FL_POETIC | FL_DIALECT_CONFLICT, crasis_agreement=true),
    "attic-ranked" => Profile(name="attic-ranked", dialects=D_ATTIC | D_PROSE, mode=:rank,
        exclude=FL_DIALECT_CONFLICT),
    "ionic" => Profile(name="ionic", dialects=D_IONIC | D_PROSE, mode=:rank),
    "epic" => Profile(name="epic", dialects=D_EPIC | D_IONIC | D_AEOLIC, mode=:rank),
    "doric" => Profile(name="doric", dialects=D_DORIC, mode=:rank),
)

function profile(name::AbstractString)
    p = get(PROFILES, name, nothing)
    p === nothing && error("unknown profile \"$name\"; known: $(join(sort!(collect(keys(PROFILES))), ", "))")
    return p
end

"""
    load_profile(path) -> Profile

Read a profile from a TOML file with any of the keys `name`, `dialects`,
`mode`, `unaugmented`, `open_compounds`, `variants`, `exclude`,
`crasis_agreement`, `ignore_accents`.
"""
function load_profile(path::AbstractString)
    t = TOML.parsefile(path)
    base = profile(get(t, "base", "all"))
    return Profile(
        name=get(t, "name", splitext(basename(path))[1]),
        dialects=haskey(t, "dialects") ? parse_dialects(t["dialects"]) : base.dialects,
        mode=Symbol(get(t, "mode", base.mode)),
        unaugmented=get(t, "unaugmented", base.unaugmented),
        open_compounds=Symbol(get(t, "open_compounds", base.open_compounds)),
        variants=haskey(t, "variants") ? Symbol.(t["variants"]) : base.variants,
        exclude=haskey(t, "exclude") ? parse_flags(join(t["exclude"], ' ')) : base.exclude,
        crasis_agreement=get(t, "crasis_agreement", base.crasis_agreement),
        ignore_accents=get(t, "ignore_accents", false),
    )
end

preferred(p::Profile, g::Generated) = compatible(p.dialects, g.dialects) && !has(g.flags, p.exclude)
accepts(p::Profile, g::Generated) = p.mode == :rank || preferred(p, g)
