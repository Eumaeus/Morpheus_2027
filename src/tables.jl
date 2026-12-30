# Minimal tab-separated table I/O. Fields never contain tabs or newlines.

struct Table
    header::Vector{String}
    rows::Vector{Vector{String}}
    col::Dict{String,Int}
end
Table(header::Vector{String}) = Table(header, Vector{String}[], Dict(h => i for (i, h) in enumerate(header)))

function read_table(path::AbstractString)
    lines = readlines(path)
    isempty(lines) && error("empty table: $path")
    t = Table(String.(split(lines[1], '\t')))
    for (n, line) in enumerate(lines[2:end])
        (isempty(line) || startswith(line, '#')) && continue
        r = String.(split(line, '\t'; keepempty=true))
        length(r) == length(t.header) || error("$path:$(n+1): expected $(length(t.header)) fields, found $(length(r))")
        push!(t.rows, r)
    end
    return t
end

function write_table(path::AbstractString, t::Table)
    mkpath(dirname(abspath(path)))
    open(path, "w") do io
        println(io, join(t.header, '\t'))
        for r in t.rows
            println(io, join(r, '\t'))
        end
    end
    return path
end

function addrow!(t::Table; kw...)
    r = fill("", length(t.header))
    for (k, v) in kw
        r[t.col[string(k)]] = string(v)
    end
    push!(t.rows, r)
    return r
end

"""Read a table as a vector of named-access rows."""
struct Row
    t::Table
    r::Vector{String}
end
Base.getindex(r::Row, k::AbstractString) = r.r[r.t.col[k]]
Base.get(r::Row, k::AbstractString, d) = haskey(r.t.col, k) ? r.r[r.t.col[k]] : d
rows(t::Table) = (Row(t, r) for r in t.rows)
