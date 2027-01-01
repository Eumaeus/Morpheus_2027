# Nine-character tags and exporters.

const POS_TAG = Dict(:verb => 'v', :noun => 'n', :adjective => 'a', :verbal_adjective => 'a', :adverb => 'd', :article => 'l',
    :particle => 'g', :conjunction => 'c', :preposition => 'r', :pronoun => 'p', :numeral => 'm',
    :interjection => 'i', :other => 'x')

const TAG_CODES = (
    person = "123", number = "spd", tense = "pifarlt", mood = "isomnp", voice = "amp",
    gender = "mfn-", case = "ngdav", degree = "cs",
)

function tagchar(f::Features, name::Symbol)
    b = getfield(f, name)
    b == 0 && return '-'
    name == :voice && b == F_MP && return 'e'
    return TAG_CODES[name][trailing_zeros(b)+1]
end

"""The nine-character Perseus/AGDT tag for one fully specified feature set."""
function postag(pos::Symbol, f::Features)
    io = IOBuffer()
    write(io, get(POS_TAG, pos, 'x'))
    for n in FEATURE_NAMES
        write(io, tagchar(f, n))
    end
    return String(take!(io))
end

"""All tags covered by an analysis."""
postags(a::Analysis) = unique!([postag(a.pos, f) for f in expand(a.features)])

"""Render a lemma that may contain `-` or `,` separators."""
function map_lemma(fn, s::AbstractString)
    parts = split(s, r"(?=[-,])|(?<=[-,])")
    return join([p in ("-", ",") || !hasgreek(p) ? String(p) : fn(p) for p in parts])
end

"""Unicode and Beta Code spellings of an input token."""
function surface_forms(token::AbstractString)
    s = String(strip(token))
    w = parse_greek(s)
    apos = !isempty(s) && isapostrophe(last(s))
    pre = !isempty(s) && isapostrophe(first(s))
    uc = hasgreek(s) ? s : (pre ? "’" : "") * to_unicode(w; oxia=true) * (apos ? "’" : "")
    bc = (pre ? "'" : "") * to_beta(w) * (apos ? "'" : "")
    return uc, bc
end

lemma_forms(l::AbstractString) = !hasgreek(l) ? (String(l), String(l)) : (map_lemma(x -> to_unicode(parse_unicode(x); oxia=true), l),
                                  map_lemma(x -> to_beta(parse_unicode(x)), l))

"""
    dramaturg_rows(token, analyses; keep_unlinked=false) -> Vector{Vector{String}}

Rows of Dramaturg's six-column TSV: form and lemma in Unicode and Beta Code,
LSJ URN, and tag. The token is echoed unchanged so that downstream indexing
finds it. Lemmata without an LSJ URN are skipped unless `keep_unlinked`.
"""
function dramaturg_rows(token::AbstractString, as::Vector{Analysis}; keep_unlinked::Bool=false)
    rows = Vector{String}[]
    seen = Set{NTuple{3,String}}()
    uc, bc = surface_forms(token)
    for a in as
        urns = isempty(a.urns) ? (keep_unlinked ? ["none"] : String[]) : a.urns
        isempty(urns) && continue
        lu, lb = lemma_forms(a.lemma)
        for t in postags(a), u in urns
            k = (lu, u, t)
            k in seen && continue
            push!(seen, k)
            push!(rows, [uc, bc, lu, lb, u, t])
        end
    end
    return rows
end

"""Write Dramaturg TSV for a list of tokens. Returns `(rows, unanalyzed, unlinked)`."""
function write_dramaturg(path::AbstractString, A::Analyzer, tokens::AbstractVector{<:AbstractString};
                         profile=ALL_DIALECTS, keep_unlinked::Bool=false)
    res = analyze_all(A, tokens; profile=profile)
    n = 0
    missing_ = String[]
    unlinked = String[]
    open(path, "w") do io
        for (t, as) in zip(tokens, res)
            isempty(as) && push!(missing_, t)
            for a in as
                isempty(a.urns) && push!(unlinked, join([t, a.lemma, join(postags(a), ',')], '\t'))
            end
            for r in dramaturg_rows(t, as; keep_unlinked=keep_unlinked)
                println(io, join(r, '\t'))
                n += 1
            end
        end
    end
    return (rows=n, unanalyzed=missing_, unlinked=unique(unlinked))
end

const FULL_HEADER = ["token", "form", "lexeme_id", "morpheus_lemma", "lemma", "pos", "features",
    "postag", "lsj_urn", "short_meaning", "beta_form", "dramaturg_lemma", "beta_lemma", "class", "dialects", "flags",
    "attested", "stem_id", "rule_id", "rules", "source", "alias_lemmata", "verb_lemmata"]

"""
    write_full(io, analyses; header=true)

Write one row per analysis, fully specified feature set, and LSJ link.

`lexeme_id` and `morpheus_lemma` (the original Morpheus lemma) identify the
lexeme independently of the displayed lemma and tag. Together with `token`,
`beta_form`, `dramaturg_lemma`, `beta_lemma`, `lsj_urn` and `postag`, each
row also reconstructs the corresponding six-column Dramaturg row, so
editorial choices recorded against either format can be joined to it.
`short_meaning` is the concise LSJ entry for that URN. `alias_lemmata` lists
other Morpheus lemmata for the same lexeme or stem.
"""
function write_full(io::IO, as::AbstractVector{Analysis}; header::Bool=true)
    header && println(io, join(FULL_HEADER, '\t'))
    for a in as
        _, bc = surface_forms(a.token)
        lu, lb = lemma_forms(a.lemma)
        for f in expand(a.features)
            t = postag(a.pos, f)
            urns = isempty(a.urns) ? [""] : a.urns
            for (i, u) in enumerate(urns)
                gloss = i <= length(a.short_meanings) ? a.short_meanings[i] : ""
                println(io, join((a.token, a.form, a.lexeme_id, a.key, a.lemma, a.pos,
                    feature_string(f), t, u, gloss, bc, lu, lb, a.class, dialect_string(a.dialects),
                    flag_string(a.flags), a.attested ? "1" : "0", a.stem_id, a.rule_id,
                    join(a.trace, ","), a.source, join(a.aliases, " "), join(a.verbs, " ")), '\t'))
            end
        end
    end
    return nothing
end
