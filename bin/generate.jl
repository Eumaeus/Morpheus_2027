# Generate inflected forms of a lexeme.
using Morpheus2027
include("cli.jl")

usage = """
usage: julia --project=. bin/generate.jl [--profile NAME] LEMMA [FEATURES...]
example: julia --project=. bin/generate.jl λύω aor ind act
"""
opts, pos = parse_args(ARGS, usage)
isempty(pos) && (println(stderr, usage); exit(1))
L = getlexicon(opts)
seen = Set{String}()
for g in generate(L, pos[1], join(pos[2:end], ' '); profile=getprofile(opts))
    line = join([to_unicode(g.form), lemma(L, g), feature_string(g.features), dialect_string(g.dialects)], '\t')
    line in seen || (push!(seen, line); println(line))
end
