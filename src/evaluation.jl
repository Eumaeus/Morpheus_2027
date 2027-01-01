# Comparison with the Morpheus baseline and scoring against gold data.

"""Classes whose endings were imported. Whole forms count as imported for every class."""
imported_classes(L::Lexicon) = Set(keys(L.endings))
in_scope(b::BaselineAnalysis, cls) = is_whole_form(b) || b.class in cls

# Compare on lemma and features. Part of speech and degree are left out:
# Morpheus -S output does not print degree, and the new tags add it.
function cmp_keys(lemma, f::Features)
    [lemma * " " * feature_string(with(x; degree=0)) for x in expand(f)]
end

mutable struct Tally
    base::Int
    found::Int
    ours::Int
    extra::Int
end
Tally() = Tally(0, 0, 0, 0)

struct Diff
    kind::String
    form::String
    lemma::String
    features::String
    class::String
    detail::String
end

struct Comparison
    forms::Int
    covered::Int
    scope_forms::Int
    scope_covered::Int
    all_base::Int
    outside_found::Int
    total::Tally
    by_class::Dict{String,Tally}
    diffs::Vector{Diff}
end

"""
    compare(A, forms, baseline; profile) -> Comparison

Compare this analyzer with Morpheus. Agreement is the share of Morpheus's
distinct (lemma, features) pairs inside the imported classes that this
analyzer also returns.
"""
function compare(A::Analyzer, forms::Vector{String}, base::Dict{String,Vector{BaselineAnalysis}};
                 profile=ALL_DIALECTS, details::Bool=true)
    cls = imported_classes(A.lexicon)
    res = analyze_all(A, forms; profile=profile)
    total = Tally()
    by = Dict{String,Tally}()
    diffs = Diff[]
    covered = scope_forms = scope_covered = all_base = outside = 0
    for (w, as) in zip(forms, res)
        B = get(base, w, BaselineAnalysis[])
        isempty(as) || (covered += 1)
        every = Dict{String,BaselineAnalysis}()
        scoped = Dict{String,BaselineAnalysis}()
        for b in B, k in cmp_keys(b.lemma, b.features)
            get!(every, k, b)
            in_scope(b, cls) && get!(scoped, k, b)
        end
        all_base += length(every)
        mine = Dict{String,Analysis}()
        for a in as
            # Credit the alias Morpheus happened to use for this lexeme.
            lem = a.key
            for al in a.aliases
                haskey(every, first(cmp_keys(al, a.features))) && (lem = al; break)
            end
            for k in cmp_keys(lem, a.features)
                get!(mine, k, a)
            end
        end
        outside += count(k -> !haskey(scoped, k) && haskey(mine, k), keys(every))
        if !isempty(scoped)
            scope_forms += 1
            isempty(as) || (scope_covered += 1)
        end
        for (k, b) in scoped
            t = get!(Tally, by, b.class)
            hit = haskey(mine, k)
            t.base += 1; total.base += 1
            if hit
                t.found += 1; total.found += 1
            elseif details
                push!(diffs, Diff("missing", w, b.lemma, String(split(k, ' '; limit=2)[2]), b.class,
                    strip(join([b.form, dialect_string(b.dialects), join(b.flags, ' '), b.derivation], ' '))))
            end
        end
        for (k, a) in mine
            # Morpheus hides unattested compounds when a deferred class matched.
            !a.attested && length(every) > length(scoped) && !haskey(every, k) && continue
            t = get!(Tally, by, a.class)
            t.ours += 1; total.ours += 1
            if !haskey(every, k)
                t.extra += 1; total.extra += 1
                details && push!(diffs, Diff("extra", w, a.key, String(split(k, ' '; limit=2)[2]), a.class,
                    strip(join([a.form, dialect_string(a.dialects), flag_string(a.flags), join(a.trace, ',')], ' '))))
            end
        end
    end
    sort!(diffs; by=d -> (d.kind, d.class, d.form, d.lemma, d.features))
    return Comparison(length(forms), covered, scope_forms, scope_covered, all_base, outside, total, by, diffs)
end

# ---------------------------------------------------------------- gold

"""
Whether a candidate tag covers a gold tag. Part of speech and degree are
ignored because annotation conventions differ, and middle-passive covers
middle or passive. Person and gender are ignored where either side omits them
on a non-verb.
"""
function tag_covers(cand::AbstractString, gold::AbstractString)
    for i in 2:8
        c, g = cand[i], gold[i]
        c == g && continue
        i == 6 && ((c == 'e' && g in "mp") || (g == 'e' && c in "mp")) && continue
        gold[1] != 'v' && i in (2, 7) && (c == '-' || g == '-') && continue
        return false
    end
    return true
end

gold_lemma(s::AbstractString) = lemma_key(replace(s, r"%?[0-9]+$" => ""))

"""Candidate (lemma key, tag) pairs for scoring."""
candidates(as::Vector{Analysis}) =
    Tuple{String,String}[(gold_lemma(l), t) for a in as for l in (a.lemma, a.aliases...) for t in postags(a)]
"""Candidates that also accept the other Morpheus lemmata of a lexeme."""
candidates_with_aliases(as::Vector{Analysis}) =
    Tuple{String,String}[(gold_lemma(l), t) for a in as for l in (a.lemma, a.aliases...) for t in postags(a)]
candidates(bs::Vector{BaselineAnalysis}) =
    [(gold_lemma(b.lemma), postag(:other, f)) for b in bs for f in expand(b.features)]

struct GoldScore
    n::Int
    analyzed::Int
    lemma::Int
    tag::Int
    both::Int
    misses::Vector{GoldToken}
end

function score_gold(toks::Vector{GoldToken}, cands::Dict{String,Vector{Tuple{String,String}}})
    an = l = t = b = 0
    misses = GoldToken[]
    for g in toks
        cs = get(cands, g.form, Tuple{String,String}[])
        isempty(cs) || (an += 1)
        gl = gold_lemma(g.lemma)
        hl = any(c -> c[1] == gl, cs)
        ht = any(c -> tag_covers(c[2], g.tag), cs)
        hb = any(c -> c[1] == gl && tag_covers(c[2], g.tag), cs)
        l += hl; t += ht; b += hb
        hb || push!(misses, g)
    end
    return GoldScore(length(toks), an, l, t, b, misses)
end

# ---------------------------------------------------------------- editorial carry-over

"""
Whether a legacy Dramaturg tag and a new tag describe the same reading.
Legacy tags may differ in part of speech, omit person on pronouns, and omit
the comparative degree.
"""
function legacy_tag_match(old::AbstractString, new::AbstractString)
    (length(old) == 9 && length(new) == 9) || return false
    (old[1] == 'v') == (new[1] == 'v') || return false
    for i in 2:9
        o, n = old[i], new[i]
        o == n && continue
        i == 2 && o == '-' && old[1] != 'v' && continue
        i == 9 && o == '-' && n == 'c' && continue
        return false
    end
    return true
end

homograph(s::AbstractString) = (m = match(r"[0-9]+$", s); m === nothing ? "" : String(m.match))
legacy_lemma(s::AbstractString) = lemma_key(replace(s, r"%?[0-9]+$" => ""))

"""
    carry_over(rows, A) -> Vector{String}

For each legacy Dramaturg row (six columns, optionally preceded by a token
URN), classify how a migration would resolve it:

- `exact`: the same form, lemma, URN and tag exist unchanged.
- `mapped`: exactly one new (lexeme, tag) matches on lemma, URN and compatible
  tag. Ties are broken by the homograph number Dramaturg kept in the Unicode
  lemma and then by the legacy part of speech.
- `ambiguous`: several new lexemes or tags match.
- `missing`: no match.
"""
function carry_over(rows::Vector{Vector{String}}, A::Analyzer; profile=ALL_DIALECTS)
    out = String[]
    for r in rows
        f = r[end-5:end]
        as = analyze(A, f[1]; profile=profile)
        if any(d -> d == f, dramaturg_rows(f[1], as))
            push!(out, "exact"); continue
        end
        lk = legacy_lemma(f[4])
        hits = Set{Tuple{String,String}}()
        numbered = Set{Tuple{String,String}}()
        num = homograph(f[3])
        for a in as
            f[5] in a.urns || continue
            ks = [k for k in (a.key, a.aliases...) if legacy_lemma(k) == lk]
            isempty(ks) && continue
            for t in postags(a)
                legacy_tag_match(f[6], t) || continue
                push!(hits, (a.lexeme_id, t))
                !isempty(num) && any(k -> homograph(k) == num, ks) && push!(numbered, (a.lexeme_id, t))
            end
        end
        isempty(numbered) || (hits = numbered)
        if length(hits) > 1
            same = filter(h -> h[2][1] == f[6][1], hits)
            isempty(same) || (hits = same)
        end
        push!(out, isempty(hits) ? "missing" : length(hits) == 1 ? "mapped" : "ambiguous")
    end
    return out
end
