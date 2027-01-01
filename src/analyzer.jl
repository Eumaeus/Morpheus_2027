# Analysis by synthesis.

"""One analysis of an input token."""
struct Analysis
    token::String
    form::String            # the generated form that matched
    lemma::String
    lexeme_id::String
    key::String             # external comparison key
    pos::Symbol
    features::Features
    class::String
    dialects::Dialects
    flags::Flags
    urns::Vector{String}
    stem_id::String
    rule_id::String
    trace::Vector{String}
    source::String
    attested::Bool
    aliases::Vector{String} # other external keys for the same lexeme
    verbs::Vector{String}   # verb keys a verbal adjective is formed from
    short_meanings::Vector{String} # LSJ short entry for each URN, or ""
end

function Base.show(io::IO, a::Analysis)
    print(io, a.form, " < ", a.lemma, " ", a.pos, " ", feature_string(a.features), " [", a.class, "]")
    a.dialects != 0 && print(io, " {", dialect_string(a.dialects), "}")
    isempty(a.trace) || print(io, " via ", join(a.trace, ","))
    gloss = first_short_meaning(a)
    isempty(gloss) || print(io, " — ", gloss)
end

"""The first non-empty LSJ short meaning attached to an analysis."""
function first_short_meaning(a::Analysis)
    for g in a.short_meanings
        isempty(g) || return g
    end
    return ""
end

"""A candidate that was considered and rejected, recorded in debug mode."""
struct Rejection
    stem_id::String
    rule_id::String
    reason::Symbol
    detail::String
end

struct Analyzer
    lexicon::Lexicon
    stems::Vector{Stem}                         # explicit and derived stems
    nom_stems::Dict{String,Vector{Int}}
    verb_stems::Dict{String,Vector{Int}}        # keyed without breathing
    aug_stems::Dict{String,Vector{Int}}
    endings::Dict{String,Vector{Ending}}
    nom_forms::Dict{String,Vector{Int}}
    verb_forms::Dict{String,Vector{Int}}
    prefixes::Dict{String,Vector{Prefix}}       # surface shape -> chains
    max_ending::Int
    max_prefix::Int
    cache::Dict{Tuple{String,UInt},Vector{Analysis}}
    lock::ReentrantLock
end

vkey(w::AbstractVector{Letter}) = barekey(w; breath=false)

"""
    Analyzer(L) -> Analyzer

Build the candidate indexes for a lexicon.
"""
function Analyzer(L::Lexicon)
    stems = copy(L.stems)
    for r in L.roots
        append!(stems, derived_stems(L, r))
    end
    nom = Dict{String,Vector{Int}}()
    verb = Dict{String,Vector{Int}}()
    aug = Dict{String,Vector{Int}}()
    for (i, s) in enumerate(stems)
        if isverb(s.class)
            k = vkey(s.form)
            pushidx!(verb, k, i)
            if !has(s.flags, FL_AUGMENTED) && !isempty(s.form)
                for v in augment(L, s.form, s.flags, s.dialects)
                    ka = vkey(v.form)
                    ka == k || pushidx!(aug, ka, i)
                end
            end
        else
            pushidx!(nom, barekey(s.form), i)
        end
    end
    ends = Dict{String,Vector{Ending}}()
    maxe = 0
    for es in values(L.endings), e in es
        push!(get!(() -> Ending[], ends, e.key), e)
        maxe = max(maxe, length(e.form))
    end
    nf = Dict{String,Vector{Int}}()
    vf = Dict{String,Vector{Int}}()
    for (i, x) in enumerate(L.forms)
        x.elided ? pushidx!(nf, barekey(x.form) * "'", i) :
        isverb(x.class) ? pushidx!(vf, vkey(x.form), i) : pushidx!(nf, barekey(x.form), i)
    end
    pre = prefix_index(L)
    maxp = maximum((length(k) for k in keys(pre)); init=0)
    return Analyzer(L, stems, nom, verb, aug, ends, nf, vf, pre, maxe, maxp, Dict(), ReentrantLock())
end

# ---------------------------------------------------------------- prefix index

const PROBE_CONTEXTS = [parse_unicode(s) for s in
    ("τα", "πα", "μα", "κα", "λα", "ρα", "σα", "στα", "ἀα", "ἁα", "ἰα", "ἱα")]

function chain_shapes(L::Lexicon, ids::Vector{String})
    # Each preverb in the chain may take its variant shape.
    res = [(Word[], UInt8(0), String[])]
    for id in ids
        p = L.preverbs[id]
        nxt = Tuple{Vector{Word},UInt8,Vector{String}}[]
        for (sh, d, tr) in res
            push!(nxt, (vcat(sh, [p.form]), d, tr))
            if !isempty(p.variant) && compatible(d, p.variant_dialects)
                push!(nxt, (vcat(sh, [p.variant]), narrow(d, p.variant_dialects), vcat(tr, [p.variant_flag])))
            end
        end
        res = nxt
    end
    return res
end

function add_prefix!(idx, key::String, p::Prefix)
    v = get!(() -> Prefix[], idx, key)
    any(q -> q.ids == p.ids && q.elide == p.elide && q.unaspirated == p.unaspirated &&
             q.outer_augment == p.outer_augment && q.trace == p.trace, v) || push!(v, p)
end

"""Enumerate the surface shapes of preverb chains up to two deep, plus attested longer ones."""
function prefix_index(L::Lexicon)
    idx = Dict{String,Vector{Prefix}}()
    ids = sort!(collect(keys(L.preverbs)))
    chains = Vector{String}[[a] for a in ids]
    for a in ids, b in ids
        a == b || push!(chains, [a, b])
    end
    for c in L.compounds
        length(c.preverbs) > 2 && push!(chains, c.preverbs)
    end
    unique!(chains)
    for ch in chains, (sh, d, tr) in chain_shapes(L, ch)
        lastp = L.preverbs[ch[end]]
        variants = Tuple{Vector{Word},Bool}[(sh, false)]
        if lastp.outer_augment && length(ch) == 1
            for v in augment(L, sh[1], UInt32(0), UInt8(0))
                v.form == sh[1] || push!(variants, ([v.form], true))
            end
        end
        for (shapes, outer) in variants, ctx in PROBE_CONTEXTS
            opts = [(false, false)]
            if isvowel(ctx[1])
                push!(opts, (true, false))
                breathing(ctx) == ROUGH && push!(opts, (false, true))
            end
            base = nothing
            for (el, un) in opts
                joined = attach_preverbs(shapes, ctx; elide=el, unaspirated=un)
                n = length(joined) - length(ctx)
                k = barekey(joined[1:n])
                if base === nothing
                    base = k
                elseif k == base
                    continue
                end
                dd = d
                t2 = tr
                if un
                    compatible(d, D_IONIC) || continue
                    dd = D_IONIC
                    t2 = vcat(tr, ["unaspirated_preverb"])
                end
                outer && (t2 = vcat(t2, ["outer_augment"]))
                add_prefix!(idx, k, Prefix(ch, shapes, el, un, outer, dd, t2))
            end
        end
    end
    return idx
end

function find_prefixes(A::Analyzer, w::Word)
    hits = Tuple{Int,Prefix}[]
    k = ""
    for i in 1:min(length(w) - 1, A.max_prefix)
        k *= barekey(view(w, i:i))
        for p in get(A.prefixes, k, ())
            push!(hits, (i, p))
        end
    end
    return hits
end

# ---------------------------------------------------------------- core search

mutable struct Search
    A::Analyzer
    w::Word
    key::String
    key_noacute::String
    profile::Profile
    unaugmented::Bool
    short_final::Bool       # the final vowel was restored after elision
    found::Vector{Generated}
    rejects::Union{Nothing,Vector{Rejection}}
end

function Search(A::Analyzer, w::Word, p::Profile, unaug::Bool, shortf::Bool, rej)
    Search(A, w, matchkey(w), matchkey(w; keepacute=false), p, unaug, shortf, Generated[], rej)
end

function consider!(S::Search, g::Generated)
    accepts(S.profile, g) || (note!(S, g.stem_id, g.rule_id, :profile, dialect_string(g.dialects)); return)
    if iscapitalized(g.form) && !iscapitalized(S.w)
        note!(S, g.stem_id, g.rule_id, :capitalized, to_unicode(g.form))
        return
    end
    if S.short_final && !isempty(g.form) && g.form[end].len == LONG && g.form[end].accent == NO_ACCENT
        note!(S, g.stem_id, g.rule_id, :long_vowel_elided, to_unicode(g.form))
        return
    end
    ok = if S.profile.ignore_accents
        barekey(g.form) == barekey(S.w)
    elseif has(g.flags, FL_FREE_ACCENT)
        barekey(g.form) == barekey(S.w)
    elseif has(g.flags, FL_ENCLITIC) && isempty(g.preverbs)
        # Nominal enclitics match with any accent; verbs accept only an acute.
        isverb(g.class) ? matchkey(g.form) == S.key_noacute : barekey(g.form) == barekey(S.w)
    else
        matchkey(g.form) == S.key
    end
    if ok
        push!(S.found, g)
    else
        S.rejects === nothing || note!(S, g.stem_id, g.rule_id, :mismatch, to_unicode(g.form))
    end
end

note!(S::Search, s, r, why, detail="") = S.rejects === nothing || push!(S.rejects, Rejection(s, r, why, detail))
rejecter(S::Search) = S.rejects === nothing ? nothing : (s, r, why) -> note!(S, s, r, why)

function try_stems!(S::Search, idxs, ends::Vector{Ending}, p::Prefix, augmented::Bool)
    L = S.A.lexicon
    rej = rejecter(S)
    for i in idxs
        s = S.A.stems[i]
        for e in ends
            e.class === s.class || continue
            if augmented && !(e.features.mood == F_IND && e.features.tense in (F_IMPF, F_AOR, F_PLUP))
                continue
            end
            for g in build(L, s, e; prefix=p, unaugmented=S.unaugmented, reject=rej)
                consider!(S, g)
            end
        end
    end
end

function search_verbs!(S::Search, body::AbstractVector{Letter}, p::Prefix)
    A = S.A
    body = collect(body)
    if !S.unaugmented
        for i in get(A.verb_forms, vkey(body), ())
            for g in build(A.lexicon, A.lexicon.forms[i]; prefix=p)
                consider!(S, g)
            end
        end
    end
    n = length(body)
    for cut in max(1, n - A.max_ending):n
        ends = get(A.endings, vkey(view(body, cut+1:n)), nothing)
        ends === nothing && continue
        k = vkey(view(body, 1:cut))
        idx = get(A.verb_stems, k, nothing)
        idx === nothing || try_stems!(S, idx, ends, p, false)
        if !S.unaugmented
            idx = get(A.aug_stems, k, nothing)
            idx === nothing || try_stems!(S, idx, ends, p, true)
        end
    end
end

function search!(S::Search)
    A, w = S.A, S.w
    if !S.unaugmented
        for i in get(A.nom_forms, barekey(w), ())
            for g in build(A.lexicon, A.lexicon.forms[i])
                consider!(S, g)
            end
        end
        n = length(w)
        for cut in max(1, n - A.max_ending):n
            ends = get(A.endings, vkey(view(w, cut+1:n)), nothing)
            ends === nothing && continue
            idx = get(A.nom_stems, barekey(view(w, 1:cut)), nothing)
            idx === nothing || try_stems!(S, idx, ends, NO_PREFIX, false)
        end
    end
    search_verbs!(S, w, NO_PREFIX)
    for (i, p) in find_prefixes(A, w)
        search_verbs!(S, w[i+1:end], p)
    end
    return S.found
end

function core_search(A::Analyzer, w::Word, p::Profile; unaugmented=false, short_final=false, rejects=nothing)
    isempty(w) && return Generated[]
    return search!(Search(A, w, p, unaugmented, short_final, rejects))
end
