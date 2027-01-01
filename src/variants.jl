# Surface rewrites applied around the core search, and the public `analyze`.

"""A generated form together with the surface rewrites that led to it."""
const Hit = Tuple{Generated,Vector{String}}

tag(gs::Vector{Generated}, tr::Vector{String}) = Hit[(g, tr) for g in gs]

struct Ctx
    A::Analyzer
    p::Profile
    unaugmented::Bool
    rejects::Union{Nothing,Vector{Rejection}}
end
enabled(c::Ctx, v::Symbol) = v in c.p.variants
core(c::Ctx, w::Word; short_final=false) =
    core_search(c.A, w, c.p; unaugmented=c.unaugmented, short_final=short_final, rejects=c.rejects)

"""Spelling alternations tried when the literal spelling fails."""
function spelling_variants(w::Word)
    out = Tuple{Word,String}[]
    for i in 1:length(w)-1
        if w[i].base == 'ξ' && w[i+1].base == 'υ'
            v = copy(w); v[i] = with_base(v[i], 'σ')
            push!(out, (v, "spelling:ξυ>συ"))
            break
        end
    end
    for i in 1:length(w)-1
        if w[i].base == 'τ' && w[i+1].base == 'τ'
            v = copy(w); v[i] = with_base(v[i], 'σ'); v[i+1] = with_base(v[i+1], 'σ')
            push!(out, (v, "spelling:ττ>σσ"))
            break
        end
    end
    return out
end

"""Respell iota subscript as adscript, or adscript after η and ω as subscript."""
function iota_variant(w::Word)
    v = Word()
    changed = false
    for (i, l) in enumerate(w)
        if l.subscript && i < length(w)
            push!(v, with_subscript(l, false), Letter('ι'))
            changed = true
        elseif l.base == 'ι' && i > 1 && v[end].base in ('η', 'ω') && !v[end].subscript &&
               l.accent == NO_ACCENT && l.breath == NO_BREATH
            v[end] = with_subscript(v[end], true)
            changed = true
        else
            push!(v, l)
        end
    end
    return changed ? v : nothing
end

function literal(c::Ctx, w::Word; short_final=false)
    hits = tag(core(c, w; short_final=short_final), String[])
    if enabled(c, :spelling)
        v = iota_variant(w)
        v === nothing || append!(hits, tag(core(c, v; short_final=short_final), ["spelling:iota"]))
    end
    (isempty(hits) && enabled(c, :spelling)) || return hits
    for (v, name) in spelling_variants(w)
        gs = core(c, v; short_final=short_final)
        isempty(gs) || return tag(gs, [name])
    end
    return hits
end

function cased(c::Ctx, w::Word; short_final=false)
    hits = literal(c, w; short_final=short_final)
    # A capital may be a proper name or the start of a sentence. Keep both readings.
    if iscapitalized(w) && enabled(c, :lowercase)
        append!(hits, tag([g for (g, _) in literal(c, decapitalize(w); short_final=short_final)], ["lowercase"]))
    end
    return hits
end

const ELIDABLE = ["α", "ι", "ο", "ε", "αι"]

function elision(c::Ctx, w::Word)
    hits = Hit[]
    isempty(w) && return hits
    last = w[end].base
    if last in ('θ', 'χ', 'φ')
        v = copy(w)
        v[end] = with_base(v[end], deaspirate(last))
        length(v) > 1 && last == 'θ' && v[end-1].base == 'χ' && (v[end-1] = with_base(v[end-1], 'κ'))
        append!(hits, elision(c, v))
    end
    ns = nsyllables(w)
    accented = hasaccent(w)
    for e in ELIDABLE
        ns == 0 && e != "ε" && continue
        add = parse_unicode(e)
        accented || (add[end] = with_accent(add[end], ACUTE))
        short = e in ("α", "ι", "αι")
        name = e == "αι" ? "elision:αι(poetic)" : "elision:" * e
        for (g, tr) in cased(c, vcat(w, add); short_final=short)
            push!(hits, (g, vcat([name], tr)))
        end
    end
    if isempty(hits) && ns > 0
        syl = syllables(w)
        w[syl[end]].accent != NO_ACCENT && return elision(c, stripaccent(w))
    end
    return hits
end

function with_suffix(c::Ctx, w::Word)
    hits = cased(c, w)
    if isempty(hits) && enabled(c, :enclitic_suffix) && length(w) > 3 && letters(w[end-2:end]) == "περ"
        for (g, tr) in cased(c, w[1:end-3])
            isverb(g.class) || push!(hits, (g, vcat(["suffix:-περ"], tr)))
        end
    end
    return hits
end

function crasis_match(w::Word, p::Word)
    length(p) <= length(w) || return false
    for i in eachindex(p)
        a, b = w[i], p[i]
        (a.base == b.base && a.breath == b.breath && a.subscript == b.subscript) || return false
        b.accent != NO_ACCENT && a.accent != b.accent && return false
    end
    return true
end

function crasis(c::Ctx, w::Word; elided::Bool=false)
    hits = Hit[]
    for r in c.A.lexicon.crasis
        crasis_match(w, r.surface) || continue
        compatible(c.p.dialects, r.dialects) || c.p.mode == :rank || continue
        rest = w[length(r.surface)+1:end]
        head = r.restored
        if hasaccent(head)
            rest = stripaccent(rest)
        else
            # An accent inside the contracted stretch moves to the restored vowel.
            for l in view(w, 1:length(r.surface))
                l.accent == NO_ACCENT && continue
                syl = syllables(head)
                isempty(syl) || (head = setaccent(head, syl[end], l.accent))
            end
        end
        v = vcat(head, rest)
        name = isempty(r.first) ? "contraction:" * r.id : "crasis:" * r.first
        for (g, tr) in (elided ? elision(c, v) : with_suffix(c, v))
            if c.p.crasis_agreement && r.constraint != NO_FEATURES && g.features.case != 0
                matches(g.features, r.constraint) || continue
            end
            push!(hits, (g, vcat([name], tr)))
        end
    end
    return hits
end

"""Whole forms that the lexicon stores in their elided spelling."""
function stored_elisions(c::Ctx, w::Word)
    S = Search(c.A, w, c.p, false, false, c.rejects)
    for i in get(c.A.nom_forms, barekey(w) * "'", ())
        for g in build(c.A.lexicon, c.A.lexicon.forms[i])
            consider!(S, g)
        end
    end
    return tag(S.found, String[])
end

function pass(c::Ctx, w::Word, elided::Bool, earlier::Bool=false)
    hits = elided ? (enabled(c, :elision) ? elision(c, w) : Hit[]) : with_suffix(c, w)
    elided && !c.unaugmented && append!(hits, stored_elisions(c, w))
    if isempty(hits) && !earlier && enabled(c, :crasis)
        hits = crasis(c, w; elided=elided)
    end
    return hits
end

function all_passes(A::Analyzer, w::Word, p::Profile, elided::Bool, rej)
    hits = pass(Ctx(A, p, false, rej), w, elided)
    if p.unaugmented
        more = pass(Ctx(A, p, true, rej), w, elided, !isempty(hits))
        # Other dialects are tried only when the epic and Ionic pass finds nothing.
        any(((g, _),) -> compatible(g.dialects, D_EPIC | D_IONIC), more) &&
            filter!(((g, _),) -> compatible(g.dialects, D_EPIC | D_IONIC), more)
        append!(hits, more)
    end
    return hits
end

function prodelision(A::Analyzer, w::Word, p::Profile, rej; elided::Bool=false)
    hits = Hit[]
    for v in ('ε', 'α')
        h = all_passes(A, vcat([Letter(v; breath=SMOOTH)], w), p, elided, rej)
        if isempty(h) && (v == 'ε' || !hasaccent(w))
            h = all_passes(A, vcat([Letter(v; breath=SMOOTH, accent=ACUTE)], stripaccent(w)), p, elided, rej)
        end
        for (g, tr) in h
            push!(hits, (g, vcat(["prodelision:" * string(v)], tr)))
        end
    end
    return hits
end

# ---------------------------------------------------------------- results

function pos_of(L::Lexicon, g::Generated)
    g.features.gender == F_ADV && return :adverb
    if g.lexeme != 0
        lp = L.lexemes[g.lexeme].pos
        lp in (:adjective, :verbal_adjective) && g.pos in (:pronoun, :adjective, :verbal_adjective) && return lp
    end
    return g.pos
end

function comparison_key(L::Lexicon, g::Generated)
    if g.lexeme != 0
        x = L.lexemes[g.lexeme]
        return isempty(x.key) ? x.id : x.key
    end
    outer, bi = open_parts(L, g)
    b = L.lexemes[bi]
    return join((to_beta(L.preverbs[i].form) for i in outer), ',') * "-" * (isempty(b.key) ? b.id : b.key)
end

function to_analysis(L::Lexicon, token::String, g::Generated, tr::Vector{String})
    x = g.lexeme != 0 ? L.lexemes[g.lexeme] : nothing
    urns = x === nothing ? String[] : get(L.links, g.lexeme, String[])
    return Analysis(token, to_unicode(g.form), lemma(L, g),
        x === nothing ? L.lexemes[g.base].id * "+" * join(g.preverbs, '+') : x.id,
        comparison_key(L, g), pos_of(L, g), g.features, g.class.id, g.dialects, g.flags,
        urns,
        g.stem_id, g.rule_id, vcat(tr, g.trace), g.source,
        x !== nothing && !x.provisional,
        x === nothing ? NO_TRACE : aliases_of(L, g),
        x === nothing ? String[] : get(L.verbs, g.lexeme, String[]),
        [get(L.glosses, u, "") for u in urns])
end

function aliases_of(L::Lexicon, g::Generated)
    a = get(L.aliases, g.lexeme, NO_TRACE)
    (isempty(L.inner_aliases) || g.base != g.lexeme) && return a
    inner = get(L.inner_aliases, first(split(g.stem_id, '+')), nothing)
    return inner === nothing ? a : vcat(a, inner)
end

function finalize(L::Lexicon, token::String, hits::Vector{Hit}, p::Profile)
    out = Analysis[]
    seen = Dict{Tuple{String,String,Features,String},Int}()
    for (g, tr) in hits
        a = to_analysis(L, token, g, tr)
        p.open_compounds == :never && !a.attested && continue
        k = (a.key, a.form, a.features, a.class)
        j = get(seen, k, 0)
        if j == 0
            push!(out, a)
            seen[k] = length(out)
        else
            o = out[j]
            d = (o.dialects == 0 || a.dialects == 0) ? UInt8(0) : o.dialects | a.dialects
            fl = o.flags
            has(a.flags, FL_UNAUGMENTED) || (fl &= ~FL_UNAUGMENTED)
            out[j] = Analysis(o.token, o.form, o.lemma, o.lexeme_id, o.key, o.pos, o.features, o.class,
                d, fl, o.urns, o.stem_id, o.rule_id, o.trace, o.source, o.attested, o.aliases, o.verbs,
                o.short_meanings)
        end
    end
    if p.open_compounds == :fallback && any(a -> a.attested, out)
        filter!(a -> a.attested, out)
    end
    rank(a) = (a.attested ? 0 : 1,
               isempty(a.urns) ? 1 : 0,
               (compatible(p.dialects, a.dialects) && !has(a.flags, p.exclude)) ? 0 : 1,
               has(a.flags, FL_UNAUGMENTED) ? 1 : 0,
               (a.dialects == 0 || a.dialects & D_ATTIC != 0) ? 0 : 1,
               a.lemma, lego_rank(a), a.class)
    sort!(out; by=rank, alg=MergeSort)
    return out
end

"""
The first English gloss in an LSJ short entry, the text after the headword.
`λέγω; say; speak` gives `say`.
"""
function first_gloss(short::AbstractString)
    isempty(short) && return ""
    parts = split(short, ';'; limit=3)
    return strip(length(parts) >= 2 ? parts[2] : parts[1])
end

"""
λέγω means "say" in nearly every occurrence. LSJ's short entry for λέγω (B)
begins with "say"; λέγω (A) begins with "lay". Rank a reading whose short
meaning starts with "say" first. le/gw2 and le/gw3 share that (B) entry, so
the Morpheus key still lists the say reading ahead of "gather, select".
Every analysis and its LSJ link stay in the result.
"""
function lego_rank(a::Analysis)
    a.key in ("le/gw1", "le/gw2", "le/gw3") || a.lemma == "λέγω" || return (0, 0)
    say = startswith(lowercase(first_gloss(first_short_meaning(a))), "say") ? 0 : 1
    keyr = a.key == "le/gw3" ? 0 : a.key == "le/gw2" ? 1 : a.key == "le/gw1" ? 2 : 0
    return (say, keyr)
end

function run_analysis(A::Analyzer, token::String, p::Profile, rej)
    s = strip(token)
    isempty(s) && return Analysis[]
    w = normalize_word(parse_greek(s))
    isempty(w) && return Analysis[]
    hits = if isapostrophe(first(s))
        :prodelision in p.variants ? prodelision(A, w, p, rej; elided=isapostrophe(last(s))) : Hit[]
    else
        all_passes(A, w, p, isapostrophe(last(s)), rej)
    end
    return finalize(A.lexicon, token, hits, p)
end

"""
    analyze(A, token; profile=ALL_DIALECTS, debug=false) -> Vector{Analysis}

Analyze one token in Unicode (or Beta Code). With `debug=true`, returns
`(analyses, rejections)` listing the candidates that were discarded and why.
"""
function analyze(A::Analyzer, token::AbstractString; profile::Union{Profile,AbstractString}=ALL_DIALECTS,
                 debug::Bool=false)
    p = profile isa Profile ? profile : Morpheus2027.profile(profile)
    t = String(token)
    if debug
        rej = Rejection[]
        res = run_analysis(A, t, p, rej)
        return res, rej
    end
    k = (t, hash((p.name, p.dialects, p.mode, p.unaugmented, p.open_compounds, p.variants,
        p.exclude, p.crasis_agreement, p.ignore_accents)))
    cached = lock(() -> get(A.cache, k, nothing), A.lock)
    cached === nothing || return cached
    res = run_analysis(A, t, p, nothing)
    lock(() -> (A.cache[k] = res), A.lock)
    return res
end

"""Analyze many tokens, in parallel when Julia has several threads."""
function analyze_all(A::Analyzer, tokens::AbstractVector{<:AbstractString}; profile=ALL_DIALECTS)
    p = profile isa Profile ? profile : Morpheus2027.profile(profile)
    out = Vector{Vector{Analysis}}(undef, length(tokens))
    Threads.@threads for i in eachindex(tokens)
        out[i] = analyze(A, tokens[i]; profile=p)
    end
    return out
end
