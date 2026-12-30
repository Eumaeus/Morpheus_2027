# Sound changes at morpheme boundaries: augment, reduplication, preverb joining.

"""A variant produced by a sound rule, with the dialects it is limited to."""
struct Variant
    form::Word
    dialects::Dialects
    rule::String
end

const EPS_SMOOTH = Letter('ε'; breath=SMOOTH)

function starts_with(w::Word, p::Word)
    length(p) <= length(w) || return false
    for i in eachindex(p)
        (w[i].base == p[i].base && w[i].breath == p[i].breath && w[i].subscript == p[i].subscript) || return false
        i == 1 && length(p) == 1 && length(w) > 1 && w[1].breath == NO_BREATH && return false
    end
    return true
end

replace_prefix(w::Word, n::Int, p::Word) = vcat(p, w[n+1:end])

"""
    augment(L, w, flags, dialects) -> Vector{Variant}

Augmented shapes of a verb stem.
"""
function augment(L::Lexicon, w::Word, flags::Flags, dialects::Dialects)
    isempty(w) && return Variant[]
    c = w[1].base
    if !isvowel(c)
        if c == 'ρ' && w[1].breath == ROUGH
            rest = vcat(has(flags, FL_SINGLE_RHO) ? [Letter('ρ')] : [Letter('ρ'), Letter('ρ')], w[2:end])
            return [Variant(pushfirst!(rest, EPS_SMOOTH), dialects, "augment:syllabic")]
        end
        rest = has(flags, FL_SYLLABIC_AUGMENT) ? vcat([Letter(c)], w) : copy(w)
        return [Variant(pushfirst!(rest, EPS_SMOOTH), dialects, "augment:syllabic")]
    end
    kind = has(flags, FL_SYLLABIC_AUGMENT) ? :syllabic : :temporal
    out = Variant[]
    for r in L.augments
        r.kind == kind || continue
        starts_with(w, r.from) || continue
        compatible(dialects, r.dialects) || continue
        form = replace_prefix(w, length(r.from), r.to)
        any(v -> v.form == form, out) || push!(out, Variant(form, narrow(dialects, r.dialects), "augment:" * r.id))
        r.exclusive && break
    end
    return out
end

deaspirate(c::Char) = c == 'θ' ? 'τ' : c == 'χ' ? 'κ' : c == 'φ' ? 'π' : c
aspirate(c::Char) = c == 'τ' ? 'θ' : c == 'κ' ? 'χ' : c == 'π' ? 'φ' : c

"""Perfect reduplication of a stem."""
function reduplicate(L::Lexicon, w::Word, flags::Flags, dialects::Dialects)
    isempty(w) && return Variant[]
    c = w[1].base
    c2 = length(w) > 1 ? w[2].base : ' '
    if isvowel(c) || c == 'ρ' || isdouble(c) ||
       (!isvowel(c2) && c2 != ' ' && !isliquid(c2)) || (c == 'γ' && c2 in ('ν', 'λ'))
        return [Variant(v.form, v.dialects, "redup:" * v.rule) for v in augment(L, w, flags, dialects)]
    end
    return [Variant(vcat([Letter(deaspirate(c)), Letter('ε')], w), dialects, "redup")]
end

"""True when a finite form of these features needs an augment."""
function needs_augment(f::Features, stem::Word, flags::Flags)
    f.mood == F_IND || return false
    (f.tense == F_IMPF || f.tense == F_AOR) && return true
    if f.tense == F_PLUP
        has(flags, FL_ATTIC_REDUPLICATION) && return true
        return isempty(stem) || !(stem[1].base in ('ε', 'η'))
    end
    return false
end

# ---------------------------------------------------------------- preverbs

letters(w::AbstractVector{Letter}) = String([l.base for l in w])
endswith_letters(w::Word, s::String) = endswith(letters(w), s)

"""
    join_preverb(p, w; elide=false, unaspirated=false) -> Word

Attach one preverb to the front of a word, applying elision, aspiration,
assimilation of ν, and doubling of ρ.
"""
function join_preverb(p::Word, w::Word; elide::Bool=false, unaspirated::Bool=false)
    isempty(w) && return p
    p = copy(stripaccent(p))
    body = copy(stripbreath(w))
    c = w[1].base
    rough = breathing(w) == ROUGH && !unaspirated
    last = p[end].base
    pl = letters(p)

    if isvowel(c)
        keeps = endswith(pl, "προ") || endswith(pl, "περι") || (endswith(pl, "αμφι") && c != 'ι')
        if keeps && !(elide && !endswith(pl, "προ"))
            # Hiatus: mark a following ι or υ so it is not read as a diphthong.
            if c in ('ι', 'υ') && last in ('α', 'ε', 'ο')
                body[1] = with_diaeresis(body[1], true)
            end
        else
            isvowel(last) && pop!(p)
            last = p[end].base
            if last == 'κ'
                p[end] = with_base(p[end], 'ξ')
            elseif rough && last in ('τ', 'π')
                p[end] = with_base(p[end], aspirate(last))
            end
        end
    elseif last == 'ν'
        if islabial(c) || c in ('μ', 'ψ')
            p[end] = with_base(p[end], 'μ')
        elseif isvelar(c) || c == 'ξ'
            p[end] = with_base(p[end], 'γ')
        elseif c in ('ρ', 'λ')
            p[end] = with_base(p[end], c)
        elseif c in ('σ', 'ζ') && endswith(pl, "συν") || c in ('σ', 'ζ') && endswith(pl, "ξυν")
            if c == 'ζ' || (length(w) > 1 && isstop(w[2].base))
                pop!(p)
            else
                p[end] = with_base(p[end], 'σ')
            end
        end
    elseif c == 'ρ' && isvowel(last)
        pushfirst!(body, Letter('ρ'))
    end
    return vcat(p, body)
end

"""Attach a chain of preverbs, outermost first."""
function attach_preverbs(chain::Vector{Word}, w::Word; elide::Bool=false, unaspirated::Bool=false)
    isempty(chain) && return w
    prefix = chain[1]
    for i in 2:length(chain)
        prefix = join_preverb(prefix, chain[i])
    end
    return join_preverb(prefix, w; elide=elide, unaspirated=unaspirated)
end

"""Whether the last syllable of an adjective stem is long, for -ότερος vs -ώτερος.
Unmarked vowels count as short."""
function penult_flag(stem::Word)
    s = syllables(stem)
    isempty(s) && return UInt32(0)
    i = s[end]
    q = quantity(stem, i; finalshort=false)
    q == LONG && return FL_LONG_PENULT
    n = length(stem)
    n >= 2 && stem[n].base == 'ι' && stem[n-1].base == 'η' && return FL_LONG_PENULT
    if i < n
        a = stem[i+1].base
        isdouble(a) && return FL_LONG_PENULT
        i + 1 < n && iscons(stem[i+1]) && iscons(stem[i+2]) && return FL_LONG_PENULT
    end
    return FL_SHORT_PENULT
end

ends_eir(stem::Word) = !isempty(stem) && stem[end].base in ('ε', 'ι', 'ρ')
