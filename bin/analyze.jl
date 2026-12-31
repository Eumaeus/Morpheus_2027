# Analyze Greek words from the command line or from a file with one word per line.
using Morpheus2027
include("cli.jl")

usage = """
usage: julia --project=. bin/analyze.jl [options] WORD...
       julia --project=. bin/analyze.jl [options] --file WORDS.txt

  --file FILE        read one word per line
  --profile NAME     all, attic, attic-ranked, ionic, epic, doric, or a .toml file
  --dramaturg FILE   write Dramaturg's six-column TSV
  --full FILE        write the full TSV with lexeme ids, dialects and provenance
  --keep-unlinked    include analyses without an LSJ URN in the Dramaturg TSV
  --debug            also list rejected candidates
  --data DIR         use another lexicon directory (--links DIR for LSJ links)
"""
opts, words = parse_args(ARGS, usage; flags=["--debug", "--keep-unlinked"])
if haskey(opts, "--file")
    append!(words, filter(w -> !isempty(w) && w != "form", strip.(readlines(opts["--file"]))))
end
isempty(words) && (println(stderr, usage); exit(1))
prof = getprofile(opts)
A = Analyzer(getlexicon(opts))

if haskey(opts, "--dramaturg")
    r = write_dramaturg(opts["--dramaturg"], A, words; profile=prof, keep_unlinked=haskey(opts, "--keep-unlinked"))
    println(stderr, "$(r.rows) rows written to $(opts["--dramaturg"]); $(length(r.unanalyzed)) of $(length(words)) words unanalyzed")
    write(opts["--dramaturg"] * ".unanalyzed", join(r.unanalyzed, '\n') * "\n")
    write(opts["--dramaturg"] * ".unlinked", join(r.unlinked, '\n') * "\n")
end
if haskey(opts, "--full")
    res = analyze_all(A, words; profile=prof)
    open(opts["--full"], "w") do io
        write_full(io, Analysis[])
        foreach(as -> write_full(io, as; header=false), res)
    end
    println(stderr, "full output written to $(opts["--full"])")
end
if !haskey(opts, "--dramaturg") && !haskey(opts, "--full")
    for w in words
        println(w)
        as, rej = haskey(opts, "--debug") ? analyze(A, w; profile=prof, debug=true) : (analyze(A, w; profile=prof), [])
        isempty(as) && println("  (no analysis)")
        for a in as
            println("  ", a, "  ", join(postags(a), ","), "  ", a.lexeme_id, " ", a.key)
        end
        for r in unique(rej)
            println("  rejected ", r.stem_id, " ", r.rule_id, ": ", r.reason, " ", r.detail)
        end
    end
end
