# Small argument parser shared by the command-line scripts.

function parse_args(args, usage; flags=String[])
    opts = Dict{String,String}()
    pos = String[]
    i = 1
    while i <= length(args)
        a = args[i]
        if a in ("-h", "--help")
            println(usage); exit(0)
        elseif a in flags
            opts[a] = "true"
        elseif startswith(a, "--")
            i < length(args) || (println(stderr, "missing value for $a\n$usage"); exit(1))
            opts[a] = args[i+1]; i += 1
        else
            push!(pos, a)
        end
        i += 1
    end
    return opts, pos
end

getprofile(opts) = (p = get(opts, "--profile", "all"); endswith(p, ".toml") ? load_profile(p) : profile(p))
getlexicon(opts) = haskey(opts, "--data") ? load_lexicon(opts["--data"]; links=get(opts, "--links", nothing)) : load_lexicon()
