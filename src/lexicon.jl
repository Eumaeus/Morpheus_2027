# Data model and loader.

"""An inflection class."""
struct InflClass
    id::String
    family::Symbol      # :noun, :adjective, :verb, :indeclinable
    pos::Symbol
    declension::Int     # 0 when not applicable
    system::Symbol      # :present, :future, :aorist, :perfect, :perfect_mp, :aorist_passive, :future_perfect, :none
    source::String
end
isverb(c::InflClass) = c.family == :verb
isperfect(c::InflClass) = c.system in (:perfect, :perfect_mp, :future_perfect)

"""A dictionary entry. `key` is the stable external key used for comparison."""
struct Lexeme
    id::String
    lemma::String       # Unicode, without homograph numbers
    pos::Symbol
    key::String
    provisional::Bool   # e.g. an automatically made plural of a personal name
    source::String
end

struct Ending
    id::String
    class::InflClass
    form::Word
    key::String
    features::Features
    accent::AccentKind
    dialects::Dialects
    flags::Flags
    notes::String
    source::String
end

"""
An inflecting stem. `preverb` names a preverb the stem must take.
`inner_preverb` records a preverb already inside the stem. It does not change
the lemma, but the `preverb-lemma` spelling Morpheus used is kept as an alias.
"""
struct Stem
    id::String
    lexeme::Int
    form::Word
    class::InflClass
    accent::AccentKind
    features::Features
    dialects::Dialects
    flags::Flags
    preverb::String
    inner_preverb::String
    derivation::String
    notes::String
    source::String
end

"""A whole-word form: indeclinables and irregular forms."""
struct WholeForm
    id::String
    lexeme::Int
    form::Word
    class::InflClass
    accent::AccentKind
    features::Features
    dialects::Dialects
    flags::Flags
    preverb::String
    inner_preverb::String
    notes::String
    source::String
    pos::Symbol         # overrides the class's part of speech
    elided::Bool        # stored in its elided spelling
end

"""A verb root whose principal parts come from a derivation pattern."""
struct Root
    id::String
    lexeme::Int
    form::Word
    pattern::String
    features::Features
    dialects::Dialects
    flags::Flags
    preverb::String
    inner_preverb::String
    notes::String
    source::String
end

struct Derivation
    id::String
    pattern::String
    suffix::Word
    class::InflClass
    accent::AccentKind
    features::Features
    dialects::Dialects
    flags::Flags
    notes::String
    source::String
end

struct Compound
    id::String
    lexeme::Int
    preverbs::Vector{String}
    base::Int
    source::String
end

struct Preverb
    id::String
    form::Word
    variant::Word       # alternative surface shape, or empty
    variant_flag::String
    variant_dialects::Dialects
    outer_augment::Bool
    source::String
end

struct AugmentRule
    id::String
    kind::Symbol        # :temporal or :syllabic
    from::Word
    to::Word
    dialects::Dialects
    exclusive::Bool
    source::String
end

struct CrasisRule
    id::String
    surface::Word
    restored::Word
    first::String       # the first word of the crasis, empty for internal contraction
    constraint::Features
    dialects::Dialects
    source::String
end

"""Column layouts of the data tables."""
const SCHEMA = Dict(
    "classes" => ["id", "family", "pos", "declension", "system", "source"],
    "lexemes" => ["id", "lemma", "pos", "key", "provisional", "source"],
    "endings" => ["id", "class", "ending", "features", "accent", "dialects", "flags", "notes", "source"],
    "stems" => ["id", "lexeme", "stem", "class", "accent", "features", "dialects", "flags", "preverb", "inner_preverb", "derivation", "notes", "source"],
    "forms" => ["id", "lexeme", "form", "class", "pos", "accent", "features", "dialects", "flags", "preverb", "inner_preverb", "notes", "source"],
    "roots" => ["id", "lexeme", "root", "pattern", "features", "dialects", "flags", "preverb", "inner_preverb", "notes", "source"],
    "derivations" => ["id", "pattern", "suffix", "class", "accent", "features", "dialects", "flags", "notes", "source"],
    "compounds" => ["id", "lexeme", "preverbs", "base", "source"],
    "preverbs" => ["id", "form", "variant", "variant_flag", "variant_dialects", "outer_augment", "source"],
    "augments" => ["id", "kind", "from", "to", "dialects", "exclusive", "source"],
    "crasis" => ["id", "surface", "restored", "first", "constraint", "dialects", "source"],
    "links" => ["lexeme", "urn", "method", "source"],
    "verb_links" => ["lexeme", "verb", "method", "source"],
)

newtable(name::AbstractString) = Table(copy(SCHEMA[name]))

mutable struct Lexicon
    classes::Dict{String,InflClass}
    lexemes::Vector{Lexeme}
    lexeme_index::Dict{String,Int}
    by_lemma::Dict{String,Vector{Int}}
    endings::Dict{String,Vector{Ending}}
    stems::Vector{Stem}
    forms::Vector{WholeForm}
    roots::Vector{Root}
    derivations::Dict{String,Vector{Derivation}}
    compounds::Vector{Compound}
    compound_index::Dict{Tuple{String,Int},Int}
    preverbs::Dict{String,Preverb}
    augments::Vector{AugmentRule}
    crasis::Vector{CrasisRule}
    links::Dict{Int,Vector{String}}
    # per-lexeme indexes
    stems_of::Dict{Int,Vector{Int}}
    forms_of::Dict{Int,Vector{Int}}
    roots_of::Dict{Int,Vector{Int}}
    compound_of::Dict{Int,Int}
    aliases::Dict{Int,Vector{String}}   # other external keys for the same lexeme
    inner_aliases::Dict{String,String}  # stem id -> `preverb-lemma` key
    verbs::Dict{Int,Vector{String}}     # verbal adjective -> verb keys
    glosses::Dict{String,String}        # LSJ URN -> short definition
end

Lexicon() = Lexicon(Dict(), Lexeme[], Dict(), Dict(), Dict(), Stem[], WholeForm[], Root[],
    Dict(), Compound[], Dict(), Dict(), AugmentRule[], CrasisRule[], Dict(), Dict(), Dict(), Dict(), Dict(), Dict(), Dict(), Dict(), Dict())

pushidx!(d::Dict{K,Vector{Int}}, k, v) where {K} = push!(get!(() -> Int[], d, k), v)

"""Interns repeated strings while loading."""
struct Interner
    strs::Dict{String,String}
    feats::Dict{String,Features}
end
Interner() = Interner(Dict(), Dict())
intern(I::Interner, s::String) = get!(I.strs, s, s)
feats(I::Interner, s::String) = get!(() -> Features(s), I.feats, s)

lemma_key(s::AbstractString) = matchkey(decapitalize(normalize_word(parse_greek(s))))

function add_lexeme!(L::Lexicon, x::Lexeme)
    haskey(L.lexeme_index, x.id) && error("duplicate lexeme id $(x.id)")
    push!(L.lexemes, x)
    i = length(L.lexemes)
    L.lexeme_index[x.id] = i
    pushidx!(L.by_lemma, lemma_key(x.lemma), i)
    return i
end

function add_alias!(L::Lexicon, i::Int, key::String)
    isempty(key) && return
    v = get!(() -> String[], L.aliases, i)
    key in v || push!(v, key)
end

function lookup(L::Lexicon, id::AbstractString)
    i = get(L.lexeme_index, id, 0)
    i == 0 && error("unknown lexeme id $id")
    return i
end

"""
    load!(L, dir) -> L

Add every table found in `dir` to the lexicon. Call it again on another
directory to layer editorial additions over the base data.
"""
function load!(L::Lexicon, dir::AbstractString)
    isdir(dir) || error("no such data directory: $dir")
    I = Interner()
    tab(name) = (p = joinpath(dir, name * ".tsv"); isfile(p) ? rows(read_table(p)) : ())
    S(r, k) = intern(I, get(r, k, ""))
    cls(r) = (c = get(L.classes, r["class"], nothing); c === nothing ? error("unknown class $(r["class"]) in $(r["id"])") : c)
    D(r) = parse_dialects(get(r, "dialects", ""))
    G(r) = parse_flags(get(r, "flags", ""))
    A(r) = parse_accent(get(r, "accent", ""))
    Fe(r) = feats(I, get(r, "features", ""))

    for r in tab("classes")
        d = r["declension"]
        L.classes[r["id"]] = InflClass(r["id"], Symbol(r["family"]), Symbol(r["pos"]),
            isempty(d) ? 0 : parse(Int, d), isempty(r["system"]) ? :none : Symbol(r["system"]), S(r, "source"))
    end
    for r in tab("lexemes")
        add_lexeme!(L, Lexeme(r["id"], r["lemma"], Symbol(r["pos"]), get(r, "key", ""),
            get(r, "provisional", "") == "1", S(r, "source")))
    end
    for r in tab("endings")
        w = decode(r["ending"])
        e = Ending(r["id"], cls(r), w, barekey(w; breath=false), Fe(r), A(r), D(r), G(r), S(r, "notes"), S(r, "source"))
        push!(get!(() -> Ending[], L.endings, e.class.id), e)
    end
    for r in tab("stems")
        s = Stem(r["id"], lookup(L, r["lexeme"]), decode(r["stem"]), cls(r), A(r), Fe(r), D(r), G(r),
            S(r, "preverb"), S(r, "inner_preverb"), S(r, "derivation"), S(r, "notes"), S(r, "source"))
        push!(L.stems, s)
        pushidx!(L.stems_of, s.lexeme, length(L.stems))
    end
    for r in tab("forms")
        f = WholeForm(r["id"], lookup(L, r["lexeme"]), decode(r["form"]), cls(r), A(r), Fe(r), D(r), G(r),
            S(r, "preverb"), S(r, "inner_preverb"), S(r, "notes"), S(r, "source"),
            isempty(get(r, "pos", "")) ? cls(r).pos : Symbol(r["pos"]),
            !isempty(r["form"]) && isapostrophe(last(r["form"])))
        push!(L.forms, f)
        pushidx!(L.forms_of, f.lexeme, length(L.forms))
    end
    for r in tab("derivations")
        d = Derivation(r["id"], S(r, "pattern"), decode(r["suffix"]), cls(r), A(r), Fe(r), D(r), G(r), S(r, "notes"), S(r, "source"))
        push!(get!(() -> Derivation[], L.derivations, d.pattern), d)
    end
    for r in tab("roots")
        x = Root(r["id"], lookup(L, r["lexeme"]), decode(r["root"]), S(r, "pattern"), Fe(r), D(r), G(r),
            S(r, "preverb"), S(r, "inner_preverb"), S(r, "notes"), S(r, "source"))
        push!(L.roots, x)
        pushidx!(L.roots_of, x.lexeme, length(L.roots))
    end
    for r in tab("preverbs")
        L.preverbs[r["id"]] = Preverb(r["id"], decode(r["form"]), decode(get(r, "variant", "")),
            S(r, "variant_flag"), parse_dialects(get(r, "variant_dialects", "")),
            get(r, "outer_augment", "") == "1", S(r, "source"))
    end
    for r in tab("compounds")
        c = Compound(r["id"], lookup(L, r["lexeme"]), String.(split(r["preverbs"], '+')), lookup(L, r["base"]), S(r, "source"))
        push!(L.compounds, c)
        main = get!(L.compound_index, (join(c.preverbs, '+'), c.base), c.lexeme)
        main == c.lexeme || add_alias!(L, main, L.lexemes[c.lexeme].key)
        get!(L.compound_of, c.lexeme, length(L.compounds))
    end
    for x in Iterators.flatten((L.stems, L.forms, L.roots))
        isempty(x.inner_preverb) && continue
        p = get(L.preverbs, x.inner_preverb, nothing)
        k = L.lexemes[x.lexeme].key
        (p === nothing || isempty(k)) || (L.inner_aliases[x.id] = to_beta(p.form) * "-" * k)
    end
    for r in tab("augments")
        push!(L.augments, AugmentRule(r["id"], Symbol(r["kind"]), decode(r["from"]), decode(r["to"]), D(r),
            get(r, "exclusive", "") == "1", S(r, "source")))
    end
    for r in tab("crasis")
        push!(L.crasis, CrasisRule(r["id"], decode(r["surface"]), decode(r["restored"]), get(r, "first", ""),
            feats(I, get(r, "constraint", "")), D(r), S(r, "source")))
    end
    for r in tab("links")
        i = get(L.lexeme_index, r["lexeme"], 0)
        i == 0 && continue
        v = get!(() -> String[], L.links, i)
        r["urn"] in v || push!(v, r["urn"])
    end
    for r in tab("verb_links")
        i = get(L.lexeme_index, r["lexeme"], 0)
        j = get(L.lexeme_index, r["verb"], 0)
        (i == 0 || j == 0) && continue
        v = get!(() -> String[], L.verbs, i)
        k = L.lexemes[j].key
        isempty(k) && (k = L.lexemes[j].lemma)
        k in v || push!(v, k)
    end
    for r in tab("short_defs")
        short = get(r, "short", "")
        isempty(short) || (L.glosses[r["urn"]] = short)
    end
    return L
end

const REPO_ROOT = normpath(joinpath(@__DIR__, ".."))
const DEFAULT_DATA = joinpath(REPO_ROOT, "data", "morpheus")
const DEFAULT_LINKS = joinpath(REPO_ROOT, "data", "lsj-links")
const DEFAULT_EDITORIAL = joinpath(REPO_ROOT, "data", "editorial")

"""
    load_lexicon([dir]; links=..., extra=[...]) -> Lexicon

Load the base lexicon, LSJ links, and any editorial additions.
"""
function load_lexicon(dir::AbstractString=DEFAULT_DATA;
                      links::Union{Nothing,AbstractString}=dir == DEFAULT_DATA ? DEFAULT_LINKS : nothing,
                      extra=dir == DEFAULT_DATA ? [DEFAULT_EDITORIAL] : String[])
    L = load!(Lexicon(), dir)
    for d in extra
        isdir(d) && load!(L, d)
    end
    links !== nothing && isdir(links) && load!(L, links)
    return L
end

"""Find lexeme indices by id, external key, or lemma."""
function find_lexemes(L::Lexicon, q::AbstractString)
    haskey(L.lexeme_index, q) && return [L.lexeme_index[q]]
    hits = get(L.by_lemma, lemma_key(q), Int[])
    if !hasgreek(q) && occursin(r"[0-9]$", q)
        return [i for i in hits if L.lexemes[i].key == q]
    end
    return hits
end
