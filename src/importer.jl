# Importer from the Morpheus stem library into this project's tables.

module Importer

using ..Morpheus2027
using ..Morpheus2027: Word, Letter, Features, NO_FEATURES, Table, newtable, addrow!, write_table,
    parse_beta, to_unicode, to_beta, encode, hasaccent, stripaccent, nsyllables, isvowel,
    feature_string, dialect_string, flag_string, parse_dialects, FLAG_BITS, with, with_diaeresis,
    with_subscript, FL_NO_COMPARISON, FL_ENCLITIC, FL_PROCLITIC, FL_PROPER_NAME, F_SG, F_ADV,
    DIALECT_BITS, D_EPIC, D_IONIC, D_DORIC, D_ATTIC, D_AEOLIC, lemma_key, barekey, normalize_word,
    decapitalize, parse_unicode, matchkey, SHA

"""The twenty most frequent inflected classes in Lysias 1."""
const MILESTONE_CLASSES = [
    "w_stem", "os_h_on", "ew_pr", "aor1", "os_ou", "h_hs", "art_adj", "aor2", "aw_pr", "os_on",
    "ow_pr", "perf_act", "reg_fut", "aor_pass", "ath_primary", "perfp_vow", "evw_pr", "hs_eos",
    "is_ews", "hs_ou",
]

const FEAT = Dict(
    "1st" => "1", "2nd" => "2", "3rd" => "3", "sg" => "sg", "pl" => "pl", "dual" => "du",
    "pres" => "pres", "imperf" => "impf", "fut" => "fut", "aor" => "aor", "perf" => "perf",
    "plup" => "plup", "futperf" => "futperf", "ind" => "ind", "subj" => "subj", "opt" => "opt",
    "imperat" => "imp", "inf" => "inf", "part" => "ptcp", "act" => "act", "mid" => "mid",
    "pass" => "pass", "mp" => "mp", "masc" => "masc", "fem" => "fem", "neut" => "neut",
    "adverbial" => "adv", "nom" => "nom", "gen" => "gen", "dat" => "dat", "acc" => "acc",
    "voc" => "voc", "comp" => "comp", "superl" => "superl",
)

const DIAL = Dict("attic" => "attic", "ionic" => "ionic", "epic" => "epic", "homeric" => "homeric",
    "doric" => "doric", "aeolic" => "aeolic", "prose" => "prose", "parad_form" => "paradigm")

const FLAGMAP = Dict(
    "nu_movable" => :movable_nu, "contr" => :contracted, "uncontr" => :uncontracted,
    "unaugmented" => :unaugmented, "has_augment" => :augmented, "syll_augment" => :syllabic_augment,
    "attic_redupl" => :attic_reduplication, "raw_sonant" => :single_rho,
    "comp_only" => :compound_only, "not_in_comp" => :simplex_only, "enclitic" => :enclitic,
    "proclitic" => :proclitic, "r_e_i_alpha" => :alpha_after_eir, "ends_in_dig" => :keep_eta,
    "long_pen" => :long_penult, "short_pen" => :short_penult, "no_comp" => :no_comparison,
    "no_circumflex" => :no_circumflex, "iterative" => :iterative, "pers_name" => :proper_name,
    "poetic" => :poetic, "redupl" => :reduplicated,
)
const ACCMAP = Dict("suff_acc" => "ending", "stem_acc" => "stem", "ant_acc" => "stem-prev")

# Descriptive labels carried through as notes; they do not change generation.
const NOTES = Set(["geog_name", "diminutive", "a_priv", "a_copul", "iota_intens", "syncope",
    "causal", "impersonal", "intrans", "frequentat", "desiderative", "n_infix", "pres_redupl",
    "no_redupl", "double_aug", "short_subj", "metath", "dissimilation", "early", "late", "later",
    "rare", "laconia", "boeotia", "megarid", "needs_acc", "root_preverb"])

const CLASS_POS = Dict(
    "adverb" => "adverb", "prep" => "preposition", "conj" => "conjunction", "connect" => "conjunction",
    "particle" => "particle", "expletive" => "particle", "exclam" => "interjection",
    "numeral" => "numeral", "article" => "article", "alphabetic" => "other", "indecl" => "noun", "art_adj" => "pronoun",
    "demonstr" => "pronoun", "indef" => "pronoun", "indef_pron" => "pronoun",
    "indef_rel_pron" => "pronoun", "interrog" => "pronoun", "pers_pron" => "pronoun",
    "pron1" => "pronoun", "pron3" => "pronoun", "relative" => "pronoun", "rel_pron" => "pronoun",
    "pron_adj1" => "pronoun", "pron_adj3" => "pronoun", "indecl_noun" => "noun",
    "irreg_decl3" => "noun", "irreg_adj1" => "adjective", "irreg_adj3" => "adjective",
)
# The generic `indecl` class mixes parts of speech.
const LEMMA_POS = Dict("ti/s" => "pronoun", "nin" => "pronoun", "e(o/s" => "pronoun",
    "duw/deka" => "numeral", "flatto/qrat" => "interjection")

const SYSTEMS = Dict("pp_pr" => "present", "pp_fu" => "future", "pp_ao" => "aorist",
    "pp_pf" => "perfect", "pp_pp" => "perfect_mp", "pp_ap" => "aorist_passive", "pp_fp" => "future_perfect")

const PREVERBS = ["a)mfi/", "a)na/", "a)nti/", "a)po/", "dia/", "ei)s", "e)k", "e)n", "e)pi/",
    "kata/", "meta/", "para/", "peri/", "pro/", "pro/s", "su/n", "u(pe/r", "u(po/"]
preverb_id(b) = to_unicode(stripaccent(parse_beta(b)))

# ------------------------------------------------------------------ reporting

mutable struct Report
    counts::Dict{String,Int}
    skipped::Vector{Vector{String}}     # reason, detail, source, record
    deferred::Dict{String,Int}
    unknown::Dict{String,Int}
    notes::Dict{String,Int}
end
Report() = Report(Dict(), Vector{String}[], Dict(), Dict(), Dict())
bump!(d, k, n=1) = (d[k] = get(d, k, 0) + n)
skip!(R::Report, reason, detail, src, rec) = push!(R.skipped, [reason, detail, src, replace(rec, '\t' => ' ')])

# ------------------------------------------------------------------ helpers

"""Stable short id derived from content."""
sid(prefix, parts...) = prefix * bytes2hex(SHA.sha1(join(parts, '\x1f')))[1:10]

valid_beta(s) = !isempty(s) && occursin(r"^\*?[)(/=\\_^+|]*[a-z][a-z)(/=\\_^+|]*$", s)
is_latin_lemma(s) = occursin(r"^[A-Z][a-z]+(-pl)?$", s)
valid_lemma(s) = is_latin_lemma(s) || occursin(r"^[)(]?\*?[)(/=\\_^+|]*[a-z][a-z)(/=\\_^+|]*(%?[0-9]+)?(-pl)?$", s)
# Some entries put the breathing before the capital marker.
fix_caps(s) = replace(s, r"^([)(])\*" => s"*\1")

"""
The stem index often writes iota adscript (`zwi` for ζῷον). Fold it into a
subscript when the lemma is written with one.
"""
function fold_adscript(w::Word, lem::AbstractString)
    occursin('|', lem) || return w
    out = Word()
    for (i, l) in enumerate(w)
        if i > 1 && l.base == 'ι' && !l.diaeresis && !isempty(out) && !out[end].subscript &&
           out[end].base in ('α', 'η', 'ω')
            out[end] = with_subscript(out[end], true)
        else
            push!(out, l)
        end
    end
    return out
end

function lemma_text(b::AbstractString)
    s = replace(b, r"-pl$" => "")
    is_latin_lemma(s) && return String(s)
    s = replace(fix_caps(s), r"%?[0-9]+$" => "")
    return to_unicode(parse_beta(s))
end

mutable struct Keys
    feats::Vector{String}
    dial::Vector{String}
    flags::UInt32
    accent::String
    notes::Vector{String}
    preverb::String
    inner::String
    deriv::String
end

function parse_keys(toks, derivs::Set{String}, R::Report)
    k = Keys(String[], String[], 0, "", String[], "", "", "")
    i = 1
    while i <= length(toks)
        t = String(toks[i]); i += 1
        isempty(t) && continue
        if t == "pb" || t == "rpb"
            i <= length(toks) || return nothing
            p = String(toks[i]); i += 1
            p in PREVERBS || return nothing
            t == "pb" ? (k.preverb = preverb_id(p)) : (k.inner = preverb_id(p))
        elseif haskey(DIAL, t)
            push!(k.dial, DIAL[t])
        elseif all(x -> haskey(FEAT, x), split(t, '/'))
            push!(k.feats, join((FEAT[x] for x in split(t, '/')), '/'))
        elseif haskey(FLAGMAP, t)
            k.flags |= FLAG_BITS[FLAGMAP[t]]
        elseif haskey(ACCMAP, t)
            k.accent = ACCMAP[t]
        elseif t == "irreg_comp" || t == "irreg_superl"
            k.flags |= FL_NO_COMPARISON
            push!(k.notes, t == "irreg_comp" ? "irregular_comparative" : "irregular_superlative")
            bump!(R.notes, t)
        elseif t in derivs
            k.deriv = t
        elseif t in NOTES || startswith(t, '*')
            push!(k.notes, t)
            bump!(R.notes, t)
        else
            bump!(R.unknown, t)
            push!(k.notes, t)
        end
    end
    return k
end

kfeats(k::Keys) = Features(join(k.feats, ' '))
kdial(k::Keys) = dialect_string(parse_dialects(join(k.dial, ' ')))

# ------------------------------------------------------------------ state

mutable struct State
    root::String
    lib::String
    R::Report
    classes::Dict{String,NTuple{4,String}}  # family, pos, declension, system
    selected::Set{String}
    used::Set{String}
    derivs::Set{String}
    origin::Dict{String,Vector{String}}
    lexemes::Dict{String,Tuple{String,String}}  # key -> (id, pos)
    T::Dict{String,Table}
    ids::Set{String}
end

function lexeme!(S::State, key::String, pos::String)
    hit = get(S.lexemes, key, nothing)
    hit === nothing || return hit[1]
    id = sid("L", key)
    base = replace(key, r"-pl$" => "")
    # Class membership decides. The `:no:`/`:aj:` markers are unreliable:
    # most two-termination adjectives in lsj.nom are marked `:no:`.
    S.lexemes[key] = (id, pos)
    src = get(S.origin, base, nothing)
    addrow!(S.T["lexemes"]; id=id, lemma=lemma_text(key), pos=pos, key=key,
        provisional=occursin('-', key) ? "1" : "",
        source=src === nothing ? "morpheus:steminds" : "morpheus:" * join(src, ','))
    return id
end

function emit!(S::State, name::String, id::String; kw...)
    id in S.ids && (bump!(S.R.counts, "duplicate rows dropped"); return)
    push!(S.ids, id)
    addrow!(S.T[name]; id=id, kw...)
    bump!(S.R.counts, name)
end

# ------------------------------------------------------------------ readers

function read_class_table(path)
    d = Dict{String,String}()
    for l in eachline(path)
        t = split(l)
        length(t) >= 3 && (d[String(t[1])] = String(t[3]))
    end
    return d
end

function classify(name, kind)
    if haskey(SYSTEMS, kind) || kind == "verbstem"
        return ("verb", "verb", "", get(SYSTEMS, kind, ""))
    end
    decl = occursin(r"[123]$", kind) ? string(last(kind)) : ""
    fam = startswith(kind, "adj") ? "adjective" : kind == "indecl" ? "indeclinable" : "noun"
    pos = get(CLASS_POS, name, fam == "adjective" ? "adjective" : "noun")
    return (fam, pos, decl, "")
end

"""Record which source files mention each lemma."""
function scan_sources!(S::State)
    dir = joinpath(S.lib, "stemsrc")
    files = sort(filter(f -> occursin(r"^(nom\.|nom[0-9]|lsj\.|vbs\.irreg$|vbs\.simp)", f), readdir(dir)))
    for f in files
        cur = ""
        for l in eachline(joinpath(dir, f))
            if startswith(l, ":le:")
                t = split(l[5:end])
                cur = isempty(t) ? "" : String(t[1])
                isempty(cur) && continue
                v = get!(() -> String[], S.origin, cur)
                f in v || push!(v, f)
            end
        end
    end
end

function import_endings!(S::State)
    for c in sort!(collect(S.selected))
        path = joinpath(S.lib, "endtables", "ascii", c * ".asc")
        isfile(path) || (skip!(S.R, "missing ending table", c, "endtables/ascii", c); continue)
        push!(S.used, c)
        fam = S.classes[c][1]
        for (n, l) in enumerate(eachline(path))
            m = match(r"^<G>(.*?)</G>\s+(.*)$", l)
            src = "morpheus:endtables/ascii/$c.asc:$n"
            m === nothing && (isempty(strip(l)) || skip!(S.R, "malformed ending", c, src, l); continue)
            e = m[1] == "*" ? "" : String(m[1])
            toks = split(m[2])[2:end]
            (isempty(e) || valid_beta(e)) || (skip!(S.R, "unreadable ending", e, src, l); continue)
            k = parse_keys(toks, S.derivs, S.R)
            k === nothing && (skip!(S.R, "unsupported preverb", c, src, l); continue)
            f = kfeats(k)
            acc = k.accent
            if fam == "verb" && acc == "stem" && !(f.mood in (Morpheus2027.F_INF, Morpheus2027.F_PTCP))
                acc = "penult"
            end
            w = encode(parse_beta(e))
            fs, ds, gs = feature_string(f), kdial(k), flag_string(k.flags)
            emit!(S, "endings", sid("E", c, e, fs, ds, gs, acc); class=c, ending=w, features=fs,
                accent=acc, dialects=ds, flags=gs, notes=join(k.notes, ' '), source=src)
        end
    end
end

function import_derivations!(S::State, patterns::Set{String})
    for p in sort!(collect(patterns))
        path = joinpath(S.lib, "derivs", "ascii", p * ".asc")
        isfile(path) || (skip!(S.R, "missing derivation table", p, "derivs/ascii", p); continue)
        for (n, l) in enumerate(eachline(path))
            t = split(l)
            length(t) < 3 && continue
            src = "morpheus:derivs/ascii/$p.asc:$n"
            suf, c = String(t[1]), String(t[2])
            haskey(S.classes, c) || (skip!(S.R, "unknown class", c, src, l); continue)
            if S.classes[c][1] != "verb"
                skip!(S.R, "nominal derivation from verb roots", c, src, l); continue
            end
            c in S.selected || (bump!(S.R.deferred, c); continue)
            if startswith(suf, '|')
                skip!(S.R, "derivation suffix starting with iota subscript", p, src, l); continue
            end
            k = parse_keys(t[4:end], S.derivs, S.R)
            w = suf == "*" ? "" : encode(parse_beta(suf); final=false)
            fs, ds, gs = feature_string(kfeats(k)), kdial(k), flag_string(k.flags)
            emit!(S, "derivations", sid("D", p, suf, c, fs, ds, gs); pattern=p, suffix=w, class=c,
                accent=k.accent, features=fs, dialects=ds, flags=gs, notes=join(k.notes, ' '), source=src)
        end
    end
end

function import_index!(S::State, file::String, patterns::Set{String})
    isv = file == "vbind"
    for (n, l) in enumerate(eachline(joinpath(S.lib, "steminds", file)))
        t = split(l)
        length(t) < 2 && continue
        key = String(t[1])
        kind = key[1] == '1' || key[1] == '2' ? :form : key[1] == '3' ? :root : :stem
        kind == :stem || (key = key[2:end])
        src = "morpheus:steminds/$file:$n"
        for rec in t[2:end]
            rec = String(rec)
            q = String.(split(rec, ':'))
            full = key * " " * rec
            length(q) < 3 && (skip!(S.R, "malformed entry", file, src, full); continue)
            form = isempty(q[1]) ? key : q[1]
            lem, c = q[2], q[3]
            valid_lemma(lem) || (skip!(S.R, "non-Greek or malformed lemma", lem, src, full); continue)
            form = fix_caps(form)
            # A few whole forms are stored already elided.
            elided = kind == :form && !isv && endswith(form, "'")
            valid_beta(elided ? chop(form) : form) || (skip!(S.R, "unreadable form", form, src, full); continue)
            w = parse_beta(form)
            kind == :form || (w = fold_adscript(w, lem))
            if kind == :root
                if !(c in S.derivs)
                    skip!(S.R, "derivation root without a pattern", c, src, full); continue
                end
                k = parse_keys(q[4:end], S.derivs, S.R)
                k === nothing && (skip!(S.R, "unsupported preverb", lem, src, full); continue)
                push!(patterns, c)
                lid = lexeme!(S, lem, "verb")
                emit!(S, "roots", sid("R", key, rec); lexeme=lid, root=encode(w; final=false), pattern=c,
                    features=feature_string(kfeats(k)), dialects=kdial(k), flags=flag_string(k.flags),
                    preverb=k.preverb, inner_preverb=k.inner, notes=join(k.notes, ' '), source=src)
                continue
            end
            haskey(S.classes, c) || (skip!(S.R, "unknown class", c, src, full); continue)
            fam, pos = S.classes[c][1], S.classes[c][2]
            if isv && fam != "verb"
                skip!(S.R, "nominal stem in the verb index", c, src, full); continue
            end
            if !isv && fam == "verb"
                skip!(S.R, "verb stem in the nominal index", c, src, full); continue
            end
            if kind == :stem && !(c in S.selected)
                bump!(S.R.deferred, c); continue
            end
            k = parse_keys(q[4:end], S.derivs, S.R)
            k === nothing && (skip!(S.R, "unsupported preverb", lem, src, full); continue)
            push!(S.used, c)
            f = kfeats(k)
            over = c == "indecl" ? get(LEMMA_POS, lem, "") : ""
            lid = lexeme!(S, lem, isempty(over) ? pos : over)
            # An indeclinable stored without an accent matches any accent.
            kind == :form && fam == "indeclinable" && !hasaccent(w) &&
                (k.flags & (FL_ENCLITIC | FL_PROCLITIC)) == 0 && (k.flags |= Morpheus2027.FL_FREE_ACCENT)
            common = (lexeme=lid, class=c, dialects=kdial(k), flags=flag_string(k.flags),
                preverb=k.preverb, inner_preverb=k.inner, notes=join(k.notes, ' '), source=src)
            if kind == :form
                acc = if (k.flags & FL_ENCLITIC) != 0
                    "enclitic"
                elseif (k.flags & FL_PROCLITIC) != 0
                    "none"
                elseif hasaccent(w) || fam == "indeclinable"
                    "fixed"
                else
                    isempty(k.accent) ? "recessive" : k.accent
                end
                emit!(S, "forms", sid("W", key, rec); form=encode(w; final=!elided) * (elided ? "’" : ""), pos=over, accent=acc,
                    features=feature_string(f), common...)
            else
                (k.flags & FL_PROPER_NAME) != 0 && f.number == 0 && (f = with(f; number=F_SG))
                acc = k.accent
                fam == "verb" && acc == "stem" && (acc = "penult")
                emit!(S, "stems", sid("S", key, rec); stem=encode(w; final=false), accent=acc,
                    features=feature_string(f), derivation=k.deriv, common...)
            end
        end
    end
end

"""Number of trailing letters two lemmata share."""
function shared_tail(a, b)
    x, y = barekey(parse_beta(a); breath=false), barekey(parse_beta(b); breath=false)
    n = 0
    for (p, q) in zip(reverse(x), reverse(y))
        p == q || break
        n += 1
    end
    return 100n - abs(length(x) - length(y))
end

function import_compounds!(S::State)
    path = joinpath(S.lib, "stemsrc", "vbs.cmp.ml")
    # Some combinations have several lemmata. The one whose ending best
    # matches the base verb comes first and becomes the default.
    lines = collect(enumerate(readlines(path)))
    group = Dict{String,Int}()
    score = Dict{Int,Int}()
    for (n, l) in lines
        t = split(l)
        length(t) == 2 || continue
        get!(group, String(t[1]), n)
        score[n] = shared_tail(split(t[1], '-')[end], t[2])
    end
    gkey(n, l) = (t = split(l); isempty(t) ? n : get(group, String(t[1]), n))
    sort!(lines; by=((n, l),) -> (gkey(n, l), -get(score, n, 0), n))
    for (n, l) in lines
        t = split(l)
        isempty(t) && continue
        src = "morpheus:stemsrc/vbs.cmp.ml:$n"
        length(t) == 2 || (skip!(S.R, "malformed compound", "", src, l); continue)
        parts = split(t[1], '-'; limit=2)
        length(parts) == 2 || (skip!(S.R, "compound without a preverb", String(t[1]), src, l); continue)
        pvs = String.(split(parts[1], ','))
        all(p -> p in PREVERBS, pvs) || (skip!(S.R, "unsupported preverb in compound", String(parts[1]), src, l); continue)
        base, lem = String(parts[2]), String(t[2])
        valid_lemma(lem) || (skip!(S.R, "non-Greek or malformed lemma", lem, src, l); continue)
        b = get(S.lexemes, base, nothing)
        b === nothing && (skip!(S.R, "compound whose base verb is absent", base, src, l); continue)
        lid = lexeme!(S, lem, "verb")
        emit!(S, "compounds", sid("C", t[1], lem); lexeme=lid, preverbs=join(preverb_id.(pvs), '+'),
            base=b[1], source=src)
    end
end

function import_preverbs!(S::State)
    outer = Set{String}()
    for l in eachline(joinpath(S.lib, "rule_files", "raw_preverbs.table"))
        t = split(l)
        length(t) >= 3 && "prevb_augment" in t && push!(outer, String(t[2]))
    end
    variants = Dict("su/n" => ("cu/n", "ξυν_for_συν", ""), "ei)s" => ("e)s", "ἐσ_for_εἰσ", ""))
    for p in PREVERBS
        v = get(variants, p, ("", "", ""))
        emit!(S, "preverbs", preverb_id(p); form=to_unicode(parse_beta(p)),
            variant=isempty(v[1]) ? "" : to_unicode(parse_beta(v[1])), variant_flag=v[2],
            variant_dialects=v[3], outer_augment=p in outer ? "1" : "",
            source="morpheus:rule_files/raw_preverbs.table")
    end
    # Report surface shapes this milestone does not generate.
    for l in eachline(joinpath(S.lib, "rule_files", "raw_preverbs.table"))
        t = split(l)
        (length(t) < 3 || startswith(l, '#')) && continue
        extra = filter(x -> !(x in ("sig_to_ci", "short_eis", "elide_preverb", "prevb_augment")), t[3:end])
        isempty(extra) || skip!(S.R, "preverb variant not supported", join(extra, ' '),
            "morpheus:rule_files/raw_preverbs.table", l)
    end
end

const C_DIAL = Dict("ATTIC" => D_ATTIC, "IONIC" => D_IONIC, "EPIC" => D_EPIC, "DORIC" => D_DORIC, "AEOLIC" => D_AEOLIC)
function c_dialects(s)
    d = UInt8(0)
    for (k, v) in C_DIAL
        occursin(k, s) && (d |= v)
    end
    return dialect_string(d)
end

function c_block(text, name)
    m = match(Regex(name * raw"\[\]\s*=\s*\{(.*?)\n\s*\};", "s"), text)
    m === nothing && error("table $name not found in the Morpheus source")
    return m[1]
end

"""Augment and crasis correspondences are stored inside C files; read them as data."""
function import_c_tables!(S::State)
    aug = read(joinpath(S.root, "src", "morphlib", "augment.c"), String)
    for (tab, kind) in (("TempAugments", "temporal"), ("SyllAugments", "syllabic"))
        for m in eachmatch(r"\"([^\"]+)\",\s*\"([^\"]+)\",\s*\(Dialect\)\s*([A-Z_|()]+),\s*([01])", c_block(aug, tab))
            emit!(S, "augments", sid("A", kind, m[1], m[2]); kind=kind, from=encode(parse_beta(m[1])),
                to=encode(parse_beta(m[2])), dialects=c_dialects(m[3]), exclusive=m[4] == "1" ? "1" : "",
                source="morpheus:src/morphlib/augment.c#$tab")
        end
    end
    cons = Dict{String,Vector{String}}()
    dc = read(joinpath(S.root, "src", "anal", "docrasis.c"), String)
    for m in eachmatch(r"\"([^\"]+)\",\s*\"([^\"]+)\",\s*([A-Z_|]+),\s*([A-Z_|]+),\s*([A-Z_|]+)", c_block(dc, "CrasTab"))
        mp = Dict("MASCULINE" => "masc", "FEMININE" => "fem", "NEUTER" => "neut", "NOMINATIVE" => "nom",
            "GENITIVE" => "gen", "DATIVE" => "dat", "ACCUSATIVE" => "acc", "VOCATIVE" => "voc",
            "SINGULAR" => "sg", "PLURAL" => "pl")
        fs = join((join((mp[x] for x in split(g, '|')), '/') for g in (m[3], m[4], m[5])), ' ')
        push!(get!(() -> String[], cons, String(m[1])), fs)
    end
    cr = read(joinpath(S.root, "src", "anal", "checkcrasis.c"), String)
    for m in eachmatch(r"\"([^\"]+)\",\s*\"([^\"]*)\",\s*\"([^\"]*)\",\s*\(Dialect\)\s*([A-Z_|()0]+)", c_block(cr, "PossCras"))
        surf, rest, first = String(m[1]), String(m[2]), String(m[3])
        src = "morpheus:src/anal/checkcrasis.c#PossCras"
        rest = replace(rest, r"^([A-Z])" => s"*\1")
        (valid_beta(surf) && valid_beta(rest)) || (skip!(S.R, "unreadable crasis rule", rest, src, m.match); continue)
        ds = c_dialects(m[4])
        for c in [feature_string(Features(join(get(cons, first, String[]), ' ')))]
            emit!(S, "crasis", sid("K", surf, rest, first, c); surface=encode(parse_beta(surf); final=false),
                restored=encode(parse_beta(rest); final=false),
                first=isempty(first) ? "" : to_unicode(parse_beta(first)), constraint=c, dialects=ds, source=src)
        end
    end
end

# ------------------------------------------------------------------ LSJ links

"""
Link lexemes to LSJ URNs by lemma: exact match first, then ignoring diacritics.
"""
function link_lsj(lexemes::Table, index::AbstractString)
    exact = Dict{String,Vector{String}}()
    loose = Dict{String,Vector{String}}()
    for l in eachline(index)
        c = split(l, '\t')
        length(c) < 2 && continue
        b = replace(lowercase(c[2]), "-" => "")
        occursin(r"^[a-z*()/=\\+|]+$", b) || continue
        w = normalize_word(decapitalize(parse_beta(b)))
        for (d, k) in ((exact, matchkey(w)), (loose, barekey(w; breath=false)))
            v = get!(() -> String[], d, k)
            c[1] in v || push!(v, String(c[1]))
        end
    end
    T = newtable("links")
    n = Dict{String,Int}()
    for r in Morpheus2027.rows(lexemes)
        if !Morpheus2027.hasgreek(r["lemma"])
            bump!(n, "unlinked"); continue
        end
        w = normalize_word(decapitalize(parse_unicode(r["lemma"])))
        k = matchkey(w)
        urns, how = get(exact, k, String[]), "exact"
        if isempty(urns)
            urns, how = get(loose, barekey(w; breath=false), String[]), "unaccented"
        end
        # Dramaturg excludes this homograph of λέγω.
        occursin("le/gw", r["key"]) && (urns = filter(u -> !endswith(u, ":n62204"), urns))
        bump!(n, isempty(urns) ? "unlinked" : how)
        length(urns) > 1 && bump!(n, "ambiguous")
        for u in urns
            addrow!(T; lexeme=r["id"], urn=u, method=how, source="dramaturg:lsj_index_beta.tsv")
        end
    end
    return T, n
end

# ------------------------------------------------------------------ driver

function write_report(S::State, dir, linkstats)
    mkpath(dir)
    T = Table(["reason", "detail", "source", "record"])
    append!(T.rows, S.R.skipped)
    write_table(joinpath(dir, "skipped.tsv"), T)
    D = Table(["class", "family", "entries"])
    for (c, n) in sort!(collect(S.R.deferred); by=x -> (-x[2], x[1]))
        addrow!(D; class=c, family=S.classes[c][1], entries=n)
    end
    write_table(joinpath(dir, "deferred-classes.tsv"), D)
    N = Table(["label", "status", "entries"])
    for (c, n) in sort!(collect(S.R.notes); by=x -> (-x[2], x[1]))
        addrow!(N; label=c, status="kept as note", entries=n)
    end
    for (c, n) in sort!(collect(S.R.unknown); by=x -> (-x[2], x[1]))
        addrow!(N; label=c, status="unknown, kept as note", entries=n)
    end
    write_table(joinpath(dir, "labels.tsv"), N)
    reasons = Dict{String,Int}()
    foreach(r -> bump!(reasons, r[1]), S.R.skipped)
    open(joinpath(dir, "summary.tsv"), "w") do io
        println(io, "group\titem\tcount")
        for (g, d) in (("imported", S.R.counts), ("skipped", reasons), ("lsj", linkstats))
            for (k, v) in sort!(collect(d); by=first)
                println(io, "$g\t$k\t$v")
            end
        end
        println(io, "deferred\tclasses\t$(length(S.R.deferred))")
        println(io, "deferred\tentries\t$(sum(values(S.R.deferred); init=0))")
    end
end

"""
    import_morpheus(root, out; classes, lsj_index, links_out)

Convert a checkout of perseids-tools/morpheus into tables under `out`.
"""
function import_morpheus(root::AbstractString, out::AbstractString;
                         classes=MILESTONE_CLASSES, lsj_index=nothing, links_out=nothing)
    lib = joinpath(root, "stemlib", "Greek")
    cls = Dict(k => classify(k, v) for (k, v) in read_class_table(joinpath(lib, "rule_files", "stemtypes.table")))
    derivs = Set(keys(read_class_table(joinpath(lib, "rule_files", "derivtypes.table"))))
    sel = classes == "all" ?
        Set(c for c in keys(cls) if isfile(joinpath(lib, "endtables", "ascii", c * ".asc"))) :
        Set{String}(classes)
    for c in sel
        haskey(cls, c) || error("unknown class $c")
    end
    T = Dict(n => newtable(n) for n in keys(Morpheus2027.SCHEMA) if n != "links")
    S = State(root, lib, Report(), cls, sel, Set{String}(), derivs, Dict(), Dict(), T, Set{String}())
    scan_sources!(S)
    import_preverbs!(S)
    import_c_tables!(S)
    import_endings!(S)
    patterns = Set{String}()
    import_index!(S, "nomind", patterns)
    import_index!(S, "vbind", patterns)
    import_derivations!(S, patterns)
    import_compounds!(S)
    for c in sort!(collect(S.used))
        fam, pos, decl, sys = cls[c]
        emit!(S, "classes", c; family=fam, pos=pos, declension=decl, system=sys,
            source="morpheus:rule_files/stemtypes.table")
    end
    for (n, t) in T
        write_table(joinpath(out, n * ".tsv"), t)
    end
    stats = Dict{String,Int}()
    if lsj_index !== nothing
        L, stats = link_lsj(T["lexemes"], lsj_index)
        write_table(joinpath(links_out, "links.tsv"), L)
    end
    write_report(S, joinpath(out, "import-report"), stats)
    return S.R
end

end # module
