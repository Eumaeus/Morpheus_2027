# Build stand-in editorial choices for Lysias 1: for each AGDT token, take the
# legacy Dramaturg row that agrees with the gold annotation.
# usage: julia --project=. bin/simulate-choices.jl Lysias_1_triplets_lemmata.tsv OUT.tsv
using Morpheus2027
using Morpheus2027: gold_lemma, tag_covers, legacy_tag_match, lemma_key, postag, is_whole_form, REPO_ROOT

rows = Dict{String,Vector{Vector{String}}}()
for l in eachline(ARGS[1])
    r = String.(split(l, '\t'))
    length(r) == 6 && push!(get!(() -> Vector{String}[], rows, lemma_key(r[1])), r)
end
_, B = read_baseline(joinpath(REPO_ROOT, "baseline/morpheus/lysias1.txt"))
toks, _ = read_agdt(joinpath(REPO_ROOT, "baseline/agdt/tlg0540.tlg001.perseus-grc1.tb.xml"))
n = 0
open(ARGS[2], "w") do io
    for t in toks
        gl = gold_lemma(t.lemma)
        hits = [r for r in get(rows, lemma_key(t.form), []) if gold_lemma(r[4]) == gl && tag_covers(r[6], t.tag)]
        isempty(hits) && continue
        r = hits[argmin([(h[6] != t.tag, h[6][1] != t.tag[1]) for h in hits])]
        cls = ""
        for b in get(B, r[2], [])
            gold_lemma(b.lemma) == gl && any(f -> legacy_tag_match(r[6], postag(f.mood == 0 ? :noun : :verb, f)), expand(b.features)) || continue
            cls = is_whole_form(b) ? "whole" : b.class
            break
        end
        println(io, join(vcat(["agdt:" * t.id], r, [cls]), '\t'))
        global n += 1
    end
end
println("$n of $(length(toks)) tokens")
