# Structured representation of Greek words.

const NO_BREATH = 0x00
const SMOOTH = 0x01
const ROUGH = 0x02

const NO_ACCENT = 0x00
const ACUTE = 0x01
const CIRCUMFLEX = 0x02
const GRAVE = 0x03

const UNKNOWN_LEN = 0x00
const SHORT = 0x01
const LONG = 0x02

"""
    Letter

One Greek letter. `base` is always a lowercase Greek letter (medial `σ` for sigma).
Diacritics and vowel length live in separate fields.
"""
struct Letter
    base::Char
    breath::UInt8
    accent::UInt8
    len::UInt8
    diaeresis::Bool
    subscript::Bool
    capital::Bool
end

Letter(base::Char; breath=NO_BREATH, accent=NO_ACCENT, len=UNKNOWN_LEN,
       diaeresis=false, subscript=false, capital=false) =
    Letter(base, breath, accent, len, diaeresis, subscript, capital)

"""A word or morpheme as a sequence of letters."""
const Word = Vector{Letter}

with_breath(l::Letter, b) = Letter(l.base, b, l.accent, l.len, l.diaeresis, l.subscript, l.capital)
with_accent(l::Letter, a) = Letter(l.base, l.breath, a, l.len, l.diaeresis, l.subscript, l.capital)
with_len(l::Letter, n) = Letter(l.base, l.breath, l.accent, n, l.diaeresis, l.subscript, l.capital)
with_diaeresis(l::Letter, d) = Letter(l.base, l.breath, l.accent, l.len, d, l.subscript, l.capital)
with_subscript(l::Letter, s) = Letter(l.base, l.breath, l.accent, l.len, l.diaeresis, s, l.capital)
with_capital(l::Letter, c) = Letter(l.base, l.breath, l.accent, l.len, l.diaeresis, l.subscript, c)
with_base(l::Letter, b::Char) = Letter(b, l.breath, l.accent, l.len, l.diaeresis, l.subscript, l.capital)

isvowel(c::Char) = c == 'α' || c == 'ε' || c == 'η' || c == 'ι' || c == 'ο' || c == 'υ' || c == 'ω'
isvowel(l::Letter) = isvowel(l.base)
iscons(l::Letter) = !isvowel(l.base)
islabial(c::Char) = c == 'π' || c == 'β' || c == 'φ'
isvelar(c::Char) = c == 'κ' || c == 'γ' || c == 'χ'
isdental(c::Char) = c == 'τ' || c == 'δ' || c == 'θ'
isliquid(c::Char) = c == 'λ' || c == 'μ' || c == 'ν' || c == 'ρ'
isdouble(c::Char) = c == 'ζ' || c == 'ξ' || c == 'ψ'
isstop(c::Char) = islabial(c) || isvelar(c) || isdental(c)

# ---------------------------------------------------------------- Beta Code

const BETA = "abgdezhqiklmncoprstufxywv"
const GREEK = collect("αβγδεζηθικλμνξοπρστυφχψωϝ")
const FROM_BETA = Dict(b => g for (b, g) in zip(BETA, GREEK))
const TO_BETA = Dict(g => b for (b, g) in zip(BETA, GREEK))

function apply_beta_mark(l::Letter, m::Char)
    m == ')' && return with_breath(l, SMOOTH)
    m == '(' && return with_breath(l, ROUGH)
    m == '/' && return with_accent(l, ACUTE)
    m == '=' && return with_accent(l, CIRCUMFLEX)
    m == '\\' && return with_accent(l, GRAVE)
    m == '_' && return with_len(l, LONG)
    m == '^' && return with_len(l, SHORT)
    m == '+' && return with_diaeresis(l, true)
    m == '|' && return with_subscript(l, true)
    return nothing
end

"""
    parse_beta(s; strict=false) -> Word

Parse Beta Code. Accepts both `*)/a` and `*a)/`. With `strict=true`, unknown
characters raise an error; otherwise they are skipped.
"""
function parse_beta(s::AbstractString; strict::Bool=false)
    w = Word()
    sizehint!(w, length(s))
    cap = false
    pending = Char[]
    for c in s
        if c == '*'
            cap = true
            continue
        end
        lc = isascii(c) ? lowercase(c) : c
        g = get(FROM_BETA, lc, nothing)
        if g !== nothing
            l = Letter(g; capital=cap || isuppercase(c))
            for m in pending
                l = apply_beta_mark(l, m)
            end
            empty!(pending)
            cap = false
            push!(w, l)
        elseif c in ")(/=\\_^+|"
            if cap
                push!(pending, c)
            elseif !isempty(w)
                w[end] = apply_beta_mark(w[end], c)
            elseif strict
                throw(ArgumentError("diacritic before any letter in \"$s\""))
            end
        elseif strict
            throw(ArgumentError("unexpected character '$c' in \"$s\""))
        end
    end
    return w
end

function beta_marks!(io::IO, l::Letter, quantity::Bool)
    if quantity
        l.len == LONG && write(io, '_')
        l.len == SHORT && write(io, '^')
    end
    l.breath == SMOOTH && write(io, ')')
    l.breath == ROUGH && write(io, '(')
    l.diaeresis && write(io, '+')
    l.accent == ACUTE && write(io, '/')
    l.accent == CIRCUMFLEX && write(io, '=')
    l.accent == GRAVE && write(io, '\\')
    l.subscript && write(io, '|')
end

"""
    to_beta(w; quantity=false, capfirst=false) -> String

Render Beta Code. By default diacritics follow a capital (`*a)/`), as in
Dramaturg's vocabulary files. `capfirst=true` gives Morpheus's `*)/a`.
"""
function to_beta(w::Word; quantity::Bool=false, capfirst::Bool=false)
    io = IOBuffer()
    for l in w
        if l.capital
            write(io, '*')
            if capfirst
                beta_marks!(io, l, quantity)
                write(io, TO_BETA[l.base])
                continue
            end
        end
        write(io, TO_BETA[l.base])
        beta_marks!(io, l, quantity)
    end
    return String(take!(io))
end

# ---------------------------------------------------------------- Unicode

const APOSTROPHES = ('\'', '\u2019', '\u02bc', '\u02b9', '\u1fbd', '\u1fbf', '\u2018', '\u00b4', '\u0384')
isapostrophe(c::Char) = c in APOSTROPHES

isgreekchar(c::Char) = ('Ͱ' <= c <= 'Ͽ') || ('ἀ' <= c <= '῿')
hasgreek(s::AbstractString) = any(c -> isgreekchar(c) && isletter(c), s)

function unicode_mark(l::Letter, m::Char)
    m == '̓' && return with_breath(l, SMOOTH)
    m == '̔' && return with_breath(l, ROUGH)
    m == '́' && return with_accent(l, ACUTE)
    m == '̀' && return with_accent(l, GRAVE)
    m == '͂' && return with_accent(l, CIRCUMFLEX)
    m == '̈' && return with_diaeresis(l, true)
    m == 'ͅ' && return with_subscript(l, true)
    m == '̄' && return with_len(l, LONG)
    m == '̆' && return with_len(l, SHORT)
    return nothing
end

"""
    parse_unicode(s) -> Word

Parse polytonic Greek in any normalization. Combining macron and breve carry
vowel length. Characters that are not Greek letters are skipped.
"""
function parse_unicode(s::AbstractString)
    w = Word()
    for c in Unicode.normalize(s, :NFD)
        if c == 'ς' || c == 'ϲ' || c == 'Ϲ'
            push!(w, Letter('σ'; capital=c == 'Ϲ'))
        elseif ('α' <= c <= 'ω') || c == 'ϝ'
            push!(w, Letter(c))
        elseif ('Α' <= c <= 'Ω') || c == 'Ϝ'
            push!(w, Letter(lowercase(c); capital=true))
        elseif !isempty(w)
            l = unicode_mark(w[end], c)
            l === nothing || (w[end] = l)
        end
    end
    return w
end

"""Parse either Unicode Greek or Beta Code."""
parse_greek(s::AbstractString) = hasgreek(s) ? parse_unicode(s) : parse_beta(s)

# Map from canonical (tonos) characters to the oxia code points Dramaturg uses.
const OXIA = let d = Dict{Char,Char}()
    for cp in 0x1F71:0x1FFB
        c = Char(cp)
        n = Unicode.normalize(string(c), :NFC)
        # Skip U+1FBE (prosgegrammeni), which also normalizes to plain iota.
        if cp != 0x1FBE && length(n) == 1 && first(n) != c
            d[first(n)] = c
        end
    end
    d
end

function write_letter(io::IO, l::Letter, final::Bool, quantity::Bool)
    b = l.base
    if b == 'σ' && final
        b = 'ς'
    end
    l.capital && (b = uppercase(b))
    write(io, b)
    if quantity
        l.len == LONG && write(io, '̄')
        l.len == SHORT && write(io, '̆')
    end
    l.diaeresis && write(io, '̈')
    l.breath == SMOOTH && write(io, '̓')
    l.breath == ROUGH && write(io, '̔')
    l.accent == ACUTE && write(io, '́')
    l.accent == GRAVE && write(io, '̀')
    l.accent == CIRCUMFLEX && write(io, '͂')
    l.subscript && write(io, 'ͅ')
end

"""
    to_unicode(w; quantity=false, oxia=false, final=true) -> String

Render Unicode Greek. `oxia=true` selects the oxia code points (U+1F71 etc.).
`final=false` keeps medial sigma at the end, for stems.
"""
function to_unicode(w::Word; quantity::Bool=false, oxia::Bool=false, final::Bool=true)
    io = IOBuffer()
    n = length(w)
    for i in 1:n
        write_letter(io, w[i], final && i == n, quantity)
    end
    s = Unicode.normalize(String(take!(io)), :NFC)
    oxia && (s = map(c -> get(OXIA, c, c), s))
    return s
end

"""Lossless Unicode form used in the data tables."""
encode(w::Word; final::Bool=true) = to_unicode(w; quantity=true, final=final)
decode(s::AbstractString) = parse_unicode(s)

# ---------------------------------------------------------------- keys

"""
    barekey(w; breath=true) -> String

Lookup key without accents, length, diaeresis or capitals. Iota subscript is
written as `ι`, so subscript and adscript spellings meet.
"""
function barekey(w::AbstractVector{Letter}; breath::Bool=true)
    io = IOBuffer()
    for l in w
        write(io, l.base)
        if breath && l.breath != NO_BREATH
            write(io, l.breath == SMOOTH ? ')' : '(')
        end
        l.subscript && write(io, 'ι')
    end
    return String(take!(io))
end

"""Comparison key: letters, initial breathing and accent. Grave counts as acute."""
function matchkey(w::AbstractVector{Letter}; keepacute::Bool=true)
    io = IOBuffer()
    seenacc = false
    seenbreath = false
    for (i, l) in enumerate(w)
        write(io, l.base)
        if l.breath != NO_BREATH && !seenbreath
            write(io, l.breath == SMOOTH ? ')' : '(')
            (iscons(l) && i == 1) || (seenbreath = true)
        elseif iscons(l) && !(i == 1 && l.base == 'ρ')
            seenbreath = true
        end
        if l.accent != NO_ACCENT && !seenacc
            seenacc = true
            if l.accent == CIRCUMFLEX
                write(io, '=')
            elseif keepacute
                write(io, '/')
            end
        end
        l.subscript && write(io, 'ι')
    end
    return String(take!(io))
end

# ---------------------------------------------------------------- syllables

"""True when letters `i-1` and `i` form a diphthong."""
function isdiphthong(w::AbstractVector{Letter}, i::Int)
    (i < 2 || i > length(w)) && return false
    a, b = w[i-1], w[i]
    (b.base == 'ι' || b.base == 'υ') || return false
    isvowel(a) || return false
    (b.diaeresis || a.breath != NO_BREATH || a.accent != NO_ACCENT || a.subscript || a.len != UNKNOWN_LEN) && return false
    a.base in ('α', 'ε', 'ο') && return true
    return b.base == 'ι' ? a.base == 'υ' : a.base == 'η'
end

"""Indices of the letter that carries each syllable's accent, left to right."""
function syllables(w::AbstractVector{Letter})
    s = Int[]
    i = length(w)
    while i >= 1
        if isvowel(w[i])
            push!(s, i)
            isdiphthong(w, i) && (i -= 1)
        end
        i -= 1
    end
    return reverse!(s)
end

nsyllables(w::AbstractVector{Letter}) = length(syllables(w))

"""
    quantity(w, i; finalshort=true) -> LONG | SHORT | UNKNOWN_LEN

Natural quantity of the syllable whose accent-bearing letter is `i`.
With `finalshort`, word-final -αι and -οι count as short.
"""
function quantity(w::AbstractVector{Letter}, i::Int; finalshort::Bool=true)
    l = w[i]
    l.len != UNKNOWN_LEN && return l.len
    l.subscript && return LONG
    if isdiphthong(w, i)
        if finalshort && i == length(w) && l.base == 'ι' && w[i-1].base in ('α', 'ο')
            return SHORT
        end
        return LONG
    end
    l.base in ('η', 'ω') && return LONG
    l.base in ('ε', 'ο') && return SHORT
    return UNKNOWN_LEN
end

# ---------------------------------------------------------------- edits

hasaccent(w::AbstractVector{Letter}) = any(l -> l.accent != NO_ACCENT, w)

function stripaccent(w::Word)
    hasaccent(w) || return w
    return [with_accent(l, NO_ACCENT) for l in w]
end

function setaccent(w::Word, i::Int, a::UInt8)
    r = copy(w)
    r[i] = with_accent(r[i], a)
    return r
end

function breathing(w::AbstractVector{Letter})
    for i in 1:min(2, length(w))
        w[i].breath != NO_BREATH && return w[i].breath
    end
    return NO_BREATH
end

function stripbreath(w::Word)
    breathing(w) == NO_BREATH && return w
    r = copy(w)
    for i in 1:min(2, length(r))
        r[i] = with_breath(r[i], NO_BREATH)
    end
    return r
end

"""Index of the letter that takes an initial breathing."""
function breathpos(w::AbstractVector{Letter})
    length(w) >= 2 || return 1
    a, b = w[1], w[2]
    (b.diaeresis || a.len != UNKNOWN_LEN || a.subscript) && return 1
    (a.base in ('α', 'ε', 'ο') && b.base in ('ι', 'υ')) && return 2
    (a.base in ('η', 'ω') && b.base == 'υ') && return 2
    return 1
end

function setbreath(w::Word, b::UInt8)
    isempty(w) && return w
    r = copy(stripbreath(w))
    i = breathpos(r)
    r[i] = with_breath(r[i], b)
    return r
end

iscapitalized(w::AbstractVector{Letter}) = !isempty(w) && w[1].capital
function decapitalize(w::Word)
    iscapitalized(w) || return w
    r = copy(w)
    r[1] = with_capital(r[1], false)
    return r
end

"""Normalize an input token: grave becomes acute and only the first accent stays."""
function normalize_word(w::Word)
    r = copy(w)
    seen = false
    for i in eachindex(r)
        a = r[i].accent
        a == NO_ACCENT && continue
        if seen
            r[i] = with_accent(r[i], NO_ACCENT)
        else
            seen = true
            a == GRAVE && (r[i] = with_accent(r[i], ACUTE))
        end
    end
    return r
end
