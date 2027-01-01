# Grammatical features, dialects and behavioral flags, stored as bit sets.

const FEATURE_VALUES = (
    person = (:first, :second, :third),
    number = (:singular, :plural, :dual),
    tense = (:present, :imperfect, :future, :aorist, :perfect, :pluperfect, :futureperfect),
    mood = (:indicative, :subjunctive, :optative, :imperative, :infinitive, :participle),
    voice = (:active, :middle, :passive),
    gender = (:masculine, :feminine, :neuter, :adverbial),
    case = (:nominative, :genitive, :dative, :accusative, :vocative),
    degree = (:comparative, :superlative),
)
const FEATURE_NAMES = keys(FEATURE_VALUES)

# Short spellings accepted in tables and queries.
const FEATURE_ALIASES = Dict{Symbol,Symbol}(
    Symbol("1") => :first, Symbol("2") => :second, Symbol("3") => :third,
    :sg => :singular, :pl => :plural, :du => :dual,
    :pres => :present, :impf => :imperfect, :imperf => :imperfect, :fut => :future,
    :aor => :aorist, :perf => :perfect, :plup => :pluperfect, :futperf => :futureperfect,
    :ind => :indicative, :subj => :subjunctive, :opt => :optative, :imp => :imperative,
    :imperat => :imperative, :inf => :infinitive, :part => :participle, :ptcp => :participle,
    :act => :active, :mid => :middle, :pass => :passive,
    :masc => :masculine, :fem => :feminine, :neut => :neuter, :adv => :adverbial,
    :nom => :nominative, :gen => :genitive, :dat => :dative, :acc => :accusative, :voc => :vocative,
    :comp => :comparative, :superl => :superlative,
)

const FEATURE_SHORT = Dict(
    :first => "1", :second => "2", :third => "3",
    :singular => "sg", :plural => "pl", :dual => "du",
    :present => "pres", :imperfect => "impf", :future => "fut", :aorist => "aor",
    :perfect => "perf", :pluperfect => "plup", :futureperfect => "futperf",
    :indicative => "ind", :subjunctive => "subj", :optative => "opt",
    :imperative => "imp", :infinitive => "inf", :participle => "ptcp",
    :active => "act", :middle => "mid", :passive => "pass",
    :masculine => "masc", :feminine => "fem", :neuter => "neut", :adverbial => "adv",
    :nominative => "nom", :genitive => "gen", :dative => "dat", :accusative => "acc", :vocative => "voc",
    :comparative => "comp", :superlative => "superl",
)

const FEATURE_LOOKUP = let d = Dict{Symbol,Tuple{Int,UInt8}}()
    for (k, f) in enumerate(FEATURE_NAMES), (j, v) in enumerate(FEATURE_VALUES[f])
        d[v] = (k, UInt8(1) << (j - 1))
    end
    for (a, v) in FEATURE_ALIASES
        d[a] = d[v]
    end
    d[:mp] = (5, 0x06)
    d[:mediopassive] = (5, 0x06)
    d
end

"""Bit for a single feature value, e.g. `F(:aorist)`."""
F(v::Symbol) = FEATURE_LOOKUP[v][2]

const F_ACTIVE = F(:active)
const F_MIDDLE = F(:middle)
const F_PASSIVE = F(:passive)
const F_MP = F_MIDDLE | F_PASSIVE
const F_NOM = F(:nominative)
const F_GEN = F(:genitive)
const F_DAT = F(:dative)
const F_ACC = F(:accusative)
const F_VOC = F(:vocative)
const F_SG = F(:singular)
const F_PL = F(:plural)
const F_DU = F(:dual)
const F_IND = F(:indicative)
const F_IMP = F(:imperative)
const F_INF = F(:infinitive)
const F_PTCP = F(:participle)
const F_IMPF = F(:imperfect)
const F_AOR = F(:aorist)
const F_PERF = F(:perfect)
const F_PLUP = F(:pluperfect)
const F_FUTPERF = F(:futureperfect)
const F_NEUT = F(:neuter)
const F_ADV = F(:adverbial)

"""
    Features

A set of grammatical features. Each field is a bit set, so one analysis can
cover several values, such as `nom/voc/acc`. Zero means unspecified.
"""
struct Features
    person::UInt8
    number::UInt8
    tense::UInt8
    mood::UInt8
    voice::UInt8
    gender::UInt8
    case::UInt8
    degree::UInt8
end

const NO_FEATURES = Features(0, 0, 0, 0, 0, 0, 0, 0)

bits(f::Features) = (f.person, f.number, f.tense, f.mood, f.voice, f.gender, f.case, f.degree)
Features(t::NTuple{8,UInt8}) = Features(t...)

function with(f::Features; person=f.person, number=f.number, tense=f.tense, mood=f.mood,
              voice=f.voice, gender=f.gender, case=f.case, degree=f.degree)
    Features(person, number, tense, mood, voice, gender, case, degree)
end

function feature_bit(v)
    s = v isa Integer ? Symbol(string(v)) : Symbol(v)
    r = get(FEATURE_LOOKUP, s, nothing)
    r === nothing && throw(ArgumentError("unknown feature value \"$v\""))
    return r
end

"""
    Features("aor ind act 3 sg")
    Features(tense=:aorist, mood=:indicative, person=3)

Build a feature set from a string or keyword arguments.
"""
function Features(s::AbstractString)
    b = zeros(UInt8, 8)
    for tok in split(s)
        for part in split(tok, '/')
            k, v = feature_bit(part)
            b[k] |= v
        end
    end
    return Features(b...)
end

function Features(; kw...)
    b = zeros(UInt8, 8)
    for (name, val) in kw
        vals = val isa Union{AbstractString,Symbol,Integer} ? (val,) : val
        for v in vals
            k, bit = feature_bit(v)
            FEATURE_NAMES[k] == name || throw(ArgumentError("\"$v\" is not a value of $name"))
            b[k] |= bit
        end
    end
    return Features(b...)
end

"""The values set for one field, as symbols."""
function values_of(f::Features, name::Symbol)
    b = getfield(f, name)
    return [v for (j, v) in enumerate(FEATURE_VALUES[name]) if b & (UInt8(1) << (j - 1)) != 0]
end

function feature_string(f::Features)
    f == NO_FEATURES && return ""
    out = String[]
    for name in (:tense, :mood, :voice, :person, :gender, :case, :degree, :number)
        name == :voice && f.voice == F_MP && (push!(out, "mp"); continue)
        vs = values_of(f, name)
        isempty(vs) || push!(out, join((FEATURE_SHORT[v] for v in vs), '/'))
    end
    return join(out, ' ')
end
Base.show(io::IO, f::Features) = print(io, "Features(\"", feature_string(f), "\")")

"""Split a feature set with combined values into fully specified ones."""
function expand(f::Features)
    res = [f]
    for name in (:gender, :case, :number)
        b = getfield(f, name)
        count_ones(b) <= 1 && continue
        next = Features[]
        for r in res, j in 0:7
            bit = UInt8(1) << j
            b & bit != 0 && push!(next, with(r; name => bit))
        end
        res = next
    end
    return res
end

"""True when every field specified in `query` overlaps `f`."""
function matches(f::Features, query::Features)
    a, q = bits(f), bits(query)
    for i in 1:8
        q[i] != 0 && (a[i] & q[i]) == 0 && return false
    end
    return true
end

"""
    restrict(stem, ending) -> Union{Features,Nothing}

Combine restrictions on a stem with the features of an ending. A restricted
field must be present and compatible on the ending. Returns `nothing` when
they conflict.
"""
function restrict(stem::Features, ending::Features)
    stem == NO_FEATURES && return ending
    s, e = bits(stem), bits(ending)
    out = e
    for i in (1, 2, 3, 4, 7)
        s[i] == 0 && continue
        v = s[i] & e[i]
        v == 0 && return nothing
        out = Base.setindex(out, v, i)
    end
    if s[5] != 0
        s[5] & e[5] == 0 && return nothing
        out = Base.setindex(out, s[5], 5)
    end
    if s[6] != 0
        if e[6] == 0
            out = Base.setindex(out, s[6], 6)
        else
            v = s[6] & e[6]
            v == 0 && return nothing
            out = Base.setindex(out, v, 6)
        end
    end
    if s[8] != 0
        if e[8] == 0
            out = Base.setindex(out, s[8], 8)
        else
            v = s[8] & e[8]
            v == 0 && return nothing
            out = Base.setindex(out, v, 8)
        end
    end
    return Features(out)
end

# ---------------------------------------------------------------- dialects

const DIALECT_BITS = Dict{String,UInt8}(
    "attic" => 0x01, "ionic" => 0x02, "aeolic" => 0x04, "homeric" => 0x08,
    "epic" => 0x18, "doric" => 0x20, "paradigm" => 0x40, "prose" => 0x80,
)
const D_ATTIC = 0x01
const D_IONIC = 0x02
const D_AEOLIC = 0x04
const D_HOMERIC = 0x08
const D_EPIC = 0x18
const D_DORIC = 0x20
const D_PARADIGM = 0x40
const D_PROSE = 0x80

"""A set of dialects. Zero means unrestricted."""
const Dialects = UInt8

function parse_dialects(s::AbstractString)
    d = 0x00
    for t in split(s)
        b = get(DIALECT_BITS, t, nothing)
        b === nothing && throw(ArgumentError("unknown dialect \"$t\""))
        d |= b
    end
    return d
end
parse_dialects(v::Union{AbstractVector,Tuple}) = parse_dialects(join(string.(collect(v)), ' '))

function dialect_string(d::Dialects)
    d == 0 && return ""
    out = String[]
    d & D_ATTIC != 0 && push!(out, "attic")
    if d & D_EPIC == D_EPIC
        push!(out, "epic")
    elseif d & D_HOMERIC != 0
        push!(out, "homeric")
    elseif d & D_EPIC != 0
        push!(out, "epic")
    end
    d & D_IONIC != 0 && push!(out, "ionic")
    d & D_DORIC != 0 && push!(out, "doric")
    d & D_AEOLIC != 0 && push!(out, "aeolic")
    d & D_PARADIGM != 0 && push!(out, "paradigm")
    d & D_PROSE != 0 && push!(out, "prose")
    return join(out, ' ')
end

compatible(a::Dialects, b::Dialects) = a == 0 || b == 0 || (a & b) != 0
"""Intersection of two dialect sets, where zero is unrestricted."""
narrow(a::Dialects, b::Dialects) = a == 0 ? b : b == 0 ? a : a & b

# ---------------------------------------------------------------- flags

const FLAG_NAMES = [
    :movable_nu, :contracted, :uncontracted, :unaugmented, :augmented, :syllabic_augment,
    :attic_reduplication, :single_rho, :compound_only, :simplex_only, :enclitic, :proclitic,
    :alpha_after_eir, :keep_eta, :long_penult, :short_penult, :no_comparison, :no_circumflex,
    :iterative, :proper_name, :poetic, :reduplicated, :unattested, :dialect_conflict, :free_accent,
]
const FLAG_BITS = Dict(n => UInt32(1) << (i - 1) for (i, n) in enumerate(FLAG_NAMES))
for (n, b) in FLAG_BITS
    @eval const $(Symbol("FL_", uppercase(string(n)))) = $b
end

const Flags = UInt32
has(f::Flags, b::Flags) = (f & b) != 0

function parse_flags(s::AbstractString)
    f = UInt32(0)
    for t in split(s)
        b = get(FLAG_BITS, Symbol(t), nothing)
        b === nothing && throw(ArgumentError("unknown flag \"$t\""))
        f |= b
    end
    return f
end
flag_string(f::Flags) = f == 0 ? "" : join((string(n) for (i, n) in enumerate(FLAG_NAMES) if has(f, UInt32(1) << (i - 1))), ' ')
