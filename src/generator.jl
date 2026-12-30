# Generation of inflected forms.

"""One generated form with the records that produced it."""
struct Generated
    form::Word
    lexeme::Int             # index into L.lexemes; 0 for an unattested compound
    base::Int               # the lexeme whose stem was used
    preverbs::Vector{String}
    features::Features
    class::InflClass
    dialects::Dialects
    flags::Flags
    stem_id::String
    rule_id::String         # ending id, or "" for whole forms
    trace::Vector{String}   # sound rules applied
    source::String
    pos::Symbol
end

const NO_PREVERBS = String[]
const NO_TRACE = String[]

"""How a chain of preverbs is realized on the surface."""
struct Prefix
    ids::Vector{String}
    shapes::Vector{Word}
    elide::Bool
    unaspirated::Bool
    outer_augment::Bool
    dialects::Dialects
    trace::Vector{String}
end
const NO_PREFIX = Prefix(String[], Word[], false, false, false, 0x00, String[])
hasprefix(p::Prefix) = !isempty(p.ids)

function prefix(L::Lexicon, ids::Vector{String})
    isempty(ids) && return NO_PREFIX
    return Prefix(ids, [L.preverbs[i].form for i in ids], false, false, false, 0x00, String[])
end
attach(p::Prefix, w::Word) = hasprefix(p) ? attach_preverbs(p.shapes, w; elide=p.elide, unaspirated=p.unaspirated) : w

"""Resolve the lexeme for a base plus preverbs, or 0 when the compound is unattested."""
function resolve_compound(L::Lexicon, base::Int, ids::Vector{String})
    isempty(ids) && return base
    return get(L.compound_index, (join(ids, '+'), base), 0)
end

# ---------------------------------------------------------------- derivation

"""Build the principal-part stems that a root yields under one derivation rule."""
function derive(L::Lexicon, r::Root, d::Derivation)
    out = Stem[]
    compatible(r.dialects, d.dialects) || return out
    dial = narrow(r.dialects, d.dialects)
    eir = ends_eir(r.form)
    if !isempty(d.suffix)
        s0 = d.suffix[1]
        if has(d.flags, FL_ALPHA_AFTER_EIR) && !eir
            return out
        end
        if s0.base == 'η' && eir && !has(r.flags, FL_KEEP_ETA)
            compatible(r.dialects, D_EPIC | D_IONIC) || return out
            dial = D_EPIC | D_IONIC
        end
        s0.diaeresis && !(isempty(r.form) || isvowel(r.form[end])) && return out
    end
    suf = d.suffix
    root = r.form
    if !isempty(suf) && suf[1].base == 'ι' && !suf[1].diaeresis && !isempty(root) &&
       root[end].base in ('α', 'η', 'ω') && !root[end].subscript && occursin('|', L.lexemes[r.lexeme].key)
        root = vcat(root[1:end-1], [with_subscript(root[end], true)])
        suf = suf[2:end]
    end
    flags = (r.flags | d.flags) & ~FL_ALPHA_AFTER_EIR
    f = r.features
    id = r.id * "+" * d.id
    if isperfect(d.class)
        for (k, v) in enumerate(reduplicate(L, root, r.flags & FL_SYLLABIC_AUGMENT, dial))
            push!(out, Stem(k == 1 ? id : "$id.$k", r.lexeme, vcat(v.form, suf), d.class, d.accent, f,
                v.dialects, (flags | FL_REDUPLICATED) & ~FL_SYLLABIC_AUGMENT, r.preverb, r.inner_preverb,
                r.pattern, r.notes, r.source))
        end
    else
        push!(out, Stem(id, r.lexeme, vcat(root, suf), d.class, d.accent, f, dial, flags,
            r.preverb, r.inner_preverb, r.pattern, r.notes, r.source))
    end
    return out
end

function derived_stems(L::Lexicon, r::Root)
    out = Stem[]
    for d in get(L.derivations, r.pattern, Derivation[])
        append!(out, derive(L, r, d))
    end
    return out
end

# ---------------------------------------------------------------- stem + ending

"""
    combine(s, e, compounded) -> Union{Tuple{Features,Dialects},Symbol}

Check whether an ending can attach to a stem. Returns the merged features and
dialects, or a symbol naming the reason for rejection.
"""
function combine(s::Stem, e::Ending, compounded::Bool)
    # Morpheus never enforced agreement between stem and ending dialects, and
    # some entries rely on that. Keep such forms, marked, so profiles can drop them.
    dial = compatible(s.dialects, e.dialects) ? narrow(s.dialects, e.dialects) : s.dialects | e.dialects
    sf = s.features
    s.class.system == :perfect && (sf = with(sf; voice=F_ACTIVE))
    f = restrict(sf, e.features)
    f === nothing && return :features

    has(s.flags, FL_ITERATIVE) && !has(e.flags, FL_ITERATIVE) && return :iterative
    has(s.flags, FL_UNCONTRACTED) && has(e.flags, FL_CONTRACTED) && return :contraction
    has(s.flags, FL_MOVABLE_NU) && !has(e.flags, FL_MOVABLE_NU) && return :movable_nu
    has(s.flags, FL_NO_COMPARISON) && e.features.degree != 0 && return :comparison
    has(e.flags, FL_COMPOUND_ONLY) && !compounded && return :compound_only
    has(e.flags, FL_SIMPLEX_ONLY) && compounded && return :simplex_only

    if has(e.flags, FL_LONG_PENULT | FL_SHORT_PENULT)
        pf = s.class.family == :adjective ? penult_flag(s.form) : UInt32(0)
        pf & e.flags == 0 && return :penult_length
    end

    if !isempty(e.form)
        c0 = e.form[1]
        eir = (ends_eir(s.form) || has(s.flags, FL_ALPHA_AFTER_EIR)) && !has(s.flags, FL_KEEP_ETA)
        if c0.base == 'η' && eir && (s.class.declension in (1, 2) || e.features.mood == F_PTCP)
            dial = D_EPIC | D_IONIC
        elseif has(e.flags, FL_ALPHA_AFTER_EIR) && !eir
            return :alpha_after_eir
        end
    end
    return (f, dial)
end

"""Choose the accent specification for a nominal, participle or infinitive."""
function nominal_accent(stem::Word, ending::Word, c::InflClass, f::Features,
                        sacc::AccentKind, eacc::AccentKind, sflags::Flags, eflags::Flags)
    flags = eflags
    circ = ultima_takes_circumflex(f, flags)
    contr = has(eflags, FL_CONTRACTED)
    finalshort = !(f.case == F_GEN || f.case == F_DAT)
    kind = sacc
    ns, ne = nsyllables(stem), nsyllables(ending)

    if c.family == :noun && c.declension == 3 && ns + ne == 2 && !isempty(stem) &&
       !has(sflags | eflags, FL_CONTRACTED) && (f.case & (F_GEN | F_DAT)) != 0
        w = vcat(stem, ending)
        syl = syllables(w)
        diph = f.number != F_DU && length(syl) == 2 && isdiphthong(w, syl[end])
        diph || (kind = ACC_ENDING)
    end
    if kind == ACC_RECESSIVE || kind == ACC_STEM_PREV
        if ns == 0
            kind = ACC_ENDING
        elseif eacc == ACC_STEM || ns == 1 ||
               (f.mood == F_INF && f.tense == F_PERF && (f.voice & F_MP) != 0) ||
               (f.mood == F_PTCP && f.voice == F_ACTIVE && f.gender == F_NEUT && f.number == F_SG &&
                (f.case == F_NOM || f.case == F_ACC))
            kind = ACC_STEM
        end
    end
    return AccentSpec(kind=kind, ultima_circumflex=circ, contracted=contr,
        stem_contracted=has(sflags, FL_CONTRACTED), final_short=finalshort,
        allow_circumflex=!has(flags, FL_ENCLITIC))
end

function finite_accent(w::Word, f::Features, flags::Flags; kind::AccentKind=ACC_RECESSIVE, limit::Int=0)
    return accentuate(w, 0, AccentSpec(kind=kind, limit=limit,
        ultima_circumflex=ultima_takes_circumflex(f, flags),
        allow_circumflex=!has(flags, FL_ENCLITIC)))
end

"""Accent a finite verb and attach its prefix."""
function finish_finite(w::Word, f::Features, flags::Flags, p::Prefix, augmented::Bool)
    if !hasprefix(p)
        return finite_accent(w, f, flags)
    end
    full = attach(p, w)
    if augmented && !p.outer_augment
        # The accent may not recede before the augment.
        hasaccent(w) && return full
        acc = finite_accent(w, f, flags)
        return attach(p, acc)
    end
    if !augmented && nsyllables(w) == 1
        # Compounds of monosyllabic verbs keep the accent on the penult.
        if f.mood == F_IMP && f.tense == F_AOR && (f.voice & F_MIDDLE) != 0 &&
           (nsyllables(vcat(p.shapes...)) == 1 || isvowel(w[1]))
            return attach(p, finite_accent(w, f, flags))
        end
        return finite_accent(full, f, flags; kind=ACC_PENULT)
    end
    return finite_accent(full, f, flags)
end


"""
    build(L, s, e; prefix, unaugmented) -> Vector{Generated}

Generate the form(s) of one stem and ending.
"""
function build(L::Lexicon, s::Stem, e::Ending; prefix::Prefix=NO_PREFIX, unaugmented::Bool=false,
               reject=nothing)
    out = Generated[]
    comp = hasprefix(prefix)
    why = nothing
    if !isempty(s.preverb) && (!comp || prefix.ids[end] != s.preverb)
        why = :needs_preverb
    elseif has(s.flags, FL_COMPOUND_ONLY) && !comp
        why = :compound_only
    elseif has(s.flags, FL_SIMPLEX_ONLY) && comp
        why = :simplex_only
    elseif !compatible(s.dialects, prefix.dialects)
        why = :dialect
    end
    if why !== nothing
        reject === nothing || reject(s.id, e.id, why)
        return out
    end
    res = combine(s, e, comp)
    if res isa Symbol
        reject === nothing || reject(s.id, e.id, res)
        return out
    end
    f, dial = res
    flags = s.flags | e.flags
    compatible(s.dialects, e.dialects) || (flags |= FL_DIALECT_CONFLICT)
    if compatible(dial, prefix.dialects)
        dial = narrow(dial, prefix.dialects)
    else
        dial |= prefix.dialects
        flags |= FL_DIALECT_CONFLICT
    end
    ids = prefix.ids
    lex = resolve_compound(L, s.lexeme, ids)
    w = vcat(s.form, e.form)
    # A written accent on the ending overrides one on the stem.
    hasaccent(e.form) && hasaccent(s.form) && (w = vcat(stripaccent(s.form), e.form))
    emit(form, d, fl, tr) = push!(out, Generated(form, lex, s.lexeme, ids, f, s.class, d, fl, s.id, e.id,
        isempty(prefix.trace) ? tr : vcat(tr, prefix.trace), s.source, s.class.pos))

    nonfinite = f.mood == F_INF || f.mood == F_PTCP
    skipaug = unaugmented || has(flags, FL_UNAUGMENTED)
    if isverb(s.class)
        aug = needs_augment(f, s.form, s.flags) && !has(s.flags, FL_AUGMENTED)
        (skipaug || prefix.outer_augment) && !aug && return out
    end

    if !isverb(s.class) || nonfinite
        spec = nominal_accent(s.form, e.form, s.class, f, s.accent, e.accent, s.flags, e.flags)
        acc = accentuate(w, length(s.form), spec)
        has(s.flags, FL_ENCLITIC) && (acc = stripaccent(acc))
        emit(attach(prefix, acc), dial, flags & ~FL_SYLLABIC_AUGMENT, NO_TRACE)
        return out
    end

    kind = e.accent == ACC_PENULT || s.accent == ACC_PENULT ? ACC_PENULT : ACC_RECESSIVE
    finish(x, fl, augmented) = kind == ACC_PENULT ? finite_accent(attach(prefix, x), f, fl; kind=kind) :
        finish_finite(x, f, fl, prefix, augmented)

    if has(s.flags, FL_AUGMENTED)
        emit(finish(w, e.flags, true), dial, flags, NO_TRACE)
    elseif needs_augment(f, s.form, s.flags)
        if skipaug
            d2 = dial == 0 ? (D_HOMERIC | D_IONIC) : dial
            fl2 = flags | FL_UNAUGMENTED
            unaugmented && !compatible(dial, D_EPIC | D_IONIC) && (fl2 |= FL_POETIC)
            emit(finish(w, s.flags, false), d2, fl2, NO_TRACE)
        else
            for v in augment(L, w, s.flags, narrow(s.dialects, prefix.dialects))
                if compatible(v.dialects, dial)
                    emit(finish(v.form, e.flags, true), narrow(v.dialects, dial), flags, [v.rule])
                else
                    emit(finish(v.form, e.flags, true), v.dialects | dial, flags | FL_DIALECT_CONFLICT, [v.rule])
                end
            end
        end
    elseif isperfect(s.class) && !isempty(w) && isvowel(w[1])
        emit(finish(w, e.flags, true), dial, flags & ~FL_SYLLABIC_AUGMENT, NO_TRACE)
    else
        emit(finish(w, s.flags, false), dial, flags & ~FL_SYLLABIC_AUGMENT, NO_TRACE)
    end
    return out
end

"""Realize a whole-word form, optionally with a prefix."""
function build(L::Lexicon, x::WholeForm; prefix::Prefix=NO_PREFIX)
    out = Generated[]
    comp = hasprefix(prefix)
    comp && !isverb(x.class) && return out
    !isempty(x.preverb) && (!comp || prefix.ids[end] != x.preverb) && return out
    has(x.flags, FL_COMPOUND_ONLY) && !comp && return out
    has(x.flags, FL_SIMPLEX_ONLY) && comp && return out
    compatible(x.dialects, prefix.dialects) || return out
    dial = narrow(x.dialects, prefix.dialects)
    f = x.features
    w = x.form
    flags = x.flags
    if !isverb(x.class)
        if !(x.accent in (ACC_FIXED, ACC_NONE, ACC_ENCLITIC)) && !hasaccent(w)
            spec = nominal_accent(w, Word(), x.class, f, x.accent == ACC_ENCLITIC ? ACC_RECESSIVE : x.accent,
                ACC_RECESSIVE, flags, flags)
            w = accentuate(w, length(w), spec)
        end
        x.accent == ACC_ENCLITIC && hasaccent(w) &&
            (w = [l.accent == ACUTE ? with_accent(l, NO_ACCENT) : l for l in w])
    elseif f.mood == F_INF || f.mood == F_PTCP
        if has(flags, FL_ENCLITIC)
            w = stripaccent(w)
        else
            spec = nominal_accent(w, Word(), x.class, f, x.accent == ACC_FIXED ? ACC_RECESSIVE : x.accent,
                ACC_RECESSIVE, flags, flags)
            w = accentuate(w, length(w), spec)
        end
        w = attach(prefix, w)
    elseif has(flags, FL_ENCLITIC) && !comp
        w = stripaccent(w)
    else
        fl = comp ? flags & ~FL_ENCLITIC : flags
        w = finish_finite(w, f, fl, prefix, false)
    end
    if isverb(x.class) && has(flags, FL_UNAUGMENTED) && dial == 0
        dial = D_HOMERIC | D_IONIC
    end
    ids = prefix.ids
    push!(out, Generated(w, resolve_compound(L, x.lexeme, ids), x.lexeme, ids, f, x.class, dial, flags,
        x.id, "", prefix.trace, x.source, x.pos))
    return out
end

# ---------------------------------------------------------------- public API

"""Lemma of a generated form. Unattested compounds are written `preverb-base`."""
function lemma(L::Lexicon, g::Generated)
    g.lexeme != 0 && return L.lexemes[g.lexeme].lemma
    outer, b = open_parts(L, g)
    return join((to_unicode(L.preverbs[i].form) for i in outer), ',') * "-" * L.lexemes[b].lemma
end

"""Split an unattested compound into outer preverbs and the longest attested inner compound."""
function open_parts(L::Lexicon, g::Generated)
    for k in 2:length(g.preverbs)
        b = resolve_compound(L, g.base, g.preverbs[k:end])
        b != 0 && return g.preverbs[1:k-1], b
    end
    return g.preverbs, g.base
end

"""All stems of a lexeme, including those derived from roots."""
function all_stems(L::Lexicon, i::Int)
    out = [L.stems[k] for k in get(L.stems_of, i, Int[])]
    for k in get(L.roots_of, i, Int[])
        append!(out, derived_stems(L, L.roots[k]))
    end
    return out
end

"""
    generate(L, lexeme, features=Features(); profile=ALL_DIALECTS) -> Vector{Generated}
    generate(L, "λύω"; tense=:aorist, mood=:infinitive, voice=:active)

Generate every form of a lexeme that matches `features`. `lexeme` may be an
id or a lemma in Unicode or Beta Code. Compound verbs are generated from
their base verb.
"""
function generate(L::Lexicon, lexeme::AbstractString, q::Features=NO_FEATURES; profile=ALL_DIALECTS, kw...)
    isempty(kw) || (q = Features(; kw...))
    hits = find_lexemes(L, lexeme)
    isempty(hits) && throw(ArgumentError("unknown lexeme \"$lexeme\""))
    out = Generated[]
    for i in hits
        append!(out, generate(L, i, q; profile=profile))
    end
    return out
end
generate(L::Lexicon, lexeme::AbstractString, q::AbstractString; kw...) = generate(L, lexeme, Features(q); kw...)

function generate(L::Lexicon, i::Int, q::Features=NO_FEATURES; profile=ALL_DIALECTS)
    out = Generated[]
    keep(g) = matches(g.features, q) && accepts(profile, g) && push!(out, g)
    jobs = Tuple{Int,Prefix}[(i, NO_PREFIX)]
    c = get(L.compound_of, i, 0)
    c != 0 && push!(jobs, (L.compounds[c].base, prefix(L, L.compounds[c].preverbs)))
    for (b, p) in jobs
        for k in get(L.forms_of, b, Int[])
            x = L.forms[k]
            matches(x.features, q) || continue
            pp = (!hasprefix(p) && !isempty(x.preverb)) ? prefix(L, [x.preverb]) : p
            foreach(keep, build(L, x; prefix=pp))
        end
        for s in all_stems(L, b)
            pp = (!hasprefix(p) && !isempty(s.preverb)) ? prefix(L, [s.preverb]) : p
            for e in get(L.endings, s.class.id, Ending[])
                # Cheap prefilter on fields the stem cannot change.
                (q.tense != 0 && e.features.tense & q.tense == 0) && continue
                (q.mood != 0 && e.features.mood & q.mood == 0) && continue
                foreach(keep, build(L, s, e; prefix=pp))
            end
        end
    end
    return out
end
