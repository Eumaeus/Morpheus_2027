# Readers for frozen Morpheus output and AGDT treebanks.

"""One analysis from `cruncher -S`."""
struct BaselineAnalysis
    form::String            # the working form, when Morpheus printed one
    lemma::String           # Morpheus lemma in Beta Code
    features::Features
    dialects::Dialects
    flags::Vector{String}
    class::String
    derivation::String
end
is_whole_form(b::BaselineAnalysis) = "indeclform" in b.flags

"""Read a text file, decompressing `.gz` with the system `gzip`."""
function read_maybe_gz(path::AbstractString)
    endswith(path, ".gz") || return readlines(path)
    return readlines(`gzip -dc $path`)
end

function morpheus_features(toks)
    return Features(join((join((Importer.FEAT[x] for x in split(t, '/')), '/')
        for t in toks if all(x -> haskey(Importer.FEAT, x), split(t, '/'))), ' '))
end
morpheus_dialects(s) = parse_dialects(join((Importer.DIAL[t] for t in split(s) if haskey(Importer.DIAL, t)), ' '))

"""Split `form,lemma` while keeping commas inside `preverb,preverb-base`."""
function split_form_lemma(s::AbstractString)
    i = findfirst(',', s)
    i === nothing && return ("", String(s))
    head = String(s[1:prevind(s, i)])
    occursin('-', s) && head in Importer.PREVERBS && return ("", String(s))
    return (head, String(s[nextind(s, i):end]))
end

function parse_nl(s::AbstractString)
    f = split(s, '\t')
    length(f) == 4 || error("unexpected Morpheus analysis: $s")
    h = split(f[1])
    form, lem = split_form_lemma(h[2])
    cl = split(strip(f[4]), ','; limit=2)
    return BaselineAnalysis(form, lem, morpheus_features(h[3:end]), morpheus_dialects(f[2]),
        String.(split(f[3])), String(cl[1]), length(cl) > 1 ? String(cl[2]) : "")
end

"""
    read_baseline(path) -> (forms, analyses)

Read `cruncher -S` output. Returns the analyzed forms in order and a
dictionary from form to its analyses.
"""
function read_baseline(path::AbstractString)
    forms = String[]
    d = Dict{String,Vector{BaselineAnalysis}}()
    cur = ""
    for l in read_maybe_gz(path)
        if startswith(l, "<NL>")
            v = get!(() -> BaselineAnalysis[], d, cur)
            for m in eachmatch(r"<NL>(.*?)</NL>", l)
                push!(v, parse_nl(m[1]))
            end
        elseif !isempty(l)
            cur = l
            haskey(d, cur) || (push!(forms, cur); d[cur] = BaselineAnalysis[])
        end
    end
    return forms, d
end

"""
    read_debug_baseline(path) -> Dict{String,Vector{BaselineAnalysis}}

Read `cruncher -S -d` output, which also lists the unattested compounds that
plain `-S` hides. Features come from the ending record.
"""
function read_debug_baseline(path::AbstractString)
    d = Dict{String,Vector{BaselineAnalysis}}()
    rec = Dict{String,String}()
    flush!() = begin
        haskey(rec, "raw") || return
        st = split(get(rec, "stem", ""), '\t')
        en = split(get(rec, "end", ""), '\t')
        (length(st) == 5 && length(en) == 5) || (empty!(rec); return)
        cl = split(strip(isempty(strip(st[5])) ? en[5] : st[5]), ','; limit=2)
        fl = String.(split(st[4] * " " * en[4]))
        push!(get!(() -> BaselineAnalysis[], d, rec["raw"]), BaselineAnalysis(rec["workw"], rec["lem"],
            morpheus_features(split(en[2])), morpheus_dialects(st[3] * " " * en[3]), unique(fl),
            String(cl[1]), length(cl) > 1 ? String(cl[2]) : ""))
        empty!(rec)
    end
    for l in read_maybe_gz(path)
        m = match(r"^:(\w+) ?(.*)$", l)
        m === nothing && continue
        m[1] == "raw" && flush!()
        rec[String(m[1])] = String(m[2])
    end
    flush!()
    return d
end

"""A hand-annotated token."""
struct GoldToken
    id::String
    form::String
    lemma::String
    tag::String
end

xmlattr(s, k) = (m = match(Regex("\\b$k=\"([^\"]*)\""), s); m === nothing ? "" : String(m[1]))

"""AGDT writes elision with a combining comma after the last consonant."""
function gold_form(s::AbstractString)
    n = Unicode.normalize(s, :NFD)
    if endswith(n, '̓') && length(n) > 1
        c = n[prevind(n, lastindex(n))]
        isvowel(lowercase(c)) || return Unicode.normalize(chop(n), :NFC) * "’"
    end
    return Unicode.normalize(s, :NFC)
end

"""
    read_agdt(path) -> (tokens, skipped)

Read the words of an AGDT 2.x file. Punctuation, inserted nodes, and the
fragments of split crasis or enclitic tokens are skipped.
"""
function read_agdt(path::AbstractString)
    out = GoldToken[]
    skipped = Dict("punctuation" => 0, "artificial" => 0, "split" => 0)
    sent = ""
    after_split = false
    for l in eachline(path)
        if occursin("<sentence", l)
            sent = xmlattr(l, "id"); after_split = false
        elseif occursin("<word", l)
            form, lem, t = xmlattr(l, "form"), xmlattr(l, "lemma"), xmlattr(l, "postag")
            if occursin("artificial=", l) || length(t) != 9
                skipped["artificial"] += 1
            elseif t[1] == 'u'
                skipped["punctuation"] += 1
            elseif occursin('-', form) || after_split
                skipped["split"] += 1
                after_split = endswith(form, '-')
            else
                push!(out, GoldToken(sent * "." * xmlattr(l, "id"), gold_form(form),
                    Unicode.normalize(lem, :NFC), t))
            end
        end
    end
    return out, skipped
end
