# Convert a Morpheus checkout into this project's tables.
# usage: julia --project=. bin/import.jl MORPHEUS_ROOT [--lsj lsj_index_beta.tsv] [--lsj-cex lsj_chicago.cex] [--lsj-short lsj_short_defs.tsv] [--classes all|a,b] [--out data]
using Morpheus2027
using Morpheus2027.Importer: import_morpheus, MILESTONE_CLASSES

isempty(ARGS) && (println(stderr, "usage: import.jl MORPHEUS_ROOT [--lsj FILE] [--lsj-cex FILE] [--lsj-short FILE] [--classes all|a,b,c] [--out DIR]"); exit(1))
opts = Dict(ARGS[i] => ARGS[i+1] for i in 2:2:length(ARGS)-1)
out = get(opts, "--out", joinpath(@__DIR__, "..", "data"))
cl = get(opts, "--classes", "")
classes = isempty(cl) || cl == "all" ? "all" : String.(split(cl, ','))
import_morpheus(ARGS[1], joinpath(out, "morpheus"); classes=classes,
    lsj_index=get(opts, "--lsj", nothing), lsj_cex=get(opts, "--lsj-cex", nothing),
    lsj_short=get(opts, "--lsj-short", nothing),
    links_out=joinpath(out, "lsj-links"))
print(read(joinpath(out, "morpheus", "import-report", "summary.tsv"), String))
