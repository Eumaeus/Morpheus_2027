# Accentuation, driven by an explicit specification.

@enum AccentKind begin
    ACC_RECESSIVE   # as far back as the law of limitation allows
    ACC_STEM        # persistent on the last syllable of the stem
    ACC_STEM_PREV   # persistent on the second-to-last syllable of the stem
    ACC_ENDING      # persistent on the ending
    ACC_PENULT      # on the penult of the whole word
    ACC_FIXED       # keep the accent written in the data
    ACC_ENCLITIC    # no accent of its own
    ACC_NONE        # no accent (proclitics)
end

const ACCENT_NAMES = Dict(
    "recessive" => ACC_RECESSIVE, "stem" => ACC_STEM, "stem-prev" => ACC_STEM_PREV,
    "ending" => ACC_ENDING, "penult" => ACC_PENULT, "fixed" => ACC_FIXED,
    "enclitic" => ACC_ENCLITIC, "none" => ACC_NONE,
)
const ACCENT_LABELS = Dict(v => k for (k, v) in ACCENT_NAMES)
parse_accent(s::AbstractString) = isempty(s) ? ACC_RECESSIVE : ACCENT_NAMES[s]

"""
    AccentSpec

Everything the accent rules need to know about one form.

- `kind`: where the accent wants to go.
- `limit`: number of leading letters the accent may not recede into
  (used to keep the accent from moving before the augment).
- `ultima_circumflex`: whether a long accented ultima takes a circumflex.
- `contracted`: the ending is contracted, so an accented ultima is circumflexed.
- `final_short`: whether word-final -αι/-οι count as short.
"""
Base.@kwdef struct AccentSpec
    kind::AccentKind = ACC_RECESSIVE
    limit::Int = 0
    ultima_circumflex::Bool = true
    contracted::Bool = false
    stem_contracted::Bool = false
    final_short::Bool = true
    allow_circumflex::Bool = true
end

"""Whether a long ultima with persistent accent takes a circumflex."""
function ultima_takes_circumflex(f::Features, flags::Flags)
    has(flags, FL_NO_CIRCUMFLEX) && return false
    has(flags, FL_CONTRACTED) && return true
    has(flags, FL_ENCLITIC) && return false
    return (f.case & (F_ACC | F_NOM)) == 0
end

islong(w, i; finalshort=true) = quantity(w, i; finalshort=finalshort) == LONG
# An unmarked dichronon in an ending is treated as short.
isshort(w, i; finalshort=true) = quantity(w, i; finalshort=finalshort) != LONG

"""
    recessive(w, syls, spec) -> Word

Place the accent as far left as allowed within the syllables `syls` of `w`.
"""
function recessive(w::Word, syls::Vector{Int}, spec::AccentSpec)
    n = length(syls)
    n == 0 && return w
    ult = syls[n]
    longult = islong(w, ult; finalshort=spec.final_short) || (n == 1 && spec.contracted)
    if longult
        n >= 2 && return setaccent(w, syls[n-1], ACUTE)
        return setaccent(w, ult, spec.ultima_circumflex ? CIRCUMFLEX : ACUTE)
    end
    n >= 3 && spec.kind != ACC_PENULT && return setaccent(w, syls[n-2], ACUTE)
    n == 1 && return setaccent(w, ult, ACUTE)
    pen = syls[n-1]
    circ = spec.allow_circumflex && islong(w, pen; finalshort=false)
    return setaccent(w, pen, circ ? CIRCUMFLEX : ACUTE)
end

"""
    accentuate(w, boundary, spec) -> Word

Return `w` with its accent. `boundary` is the number of letters in the stem.
An accent already present in `w` wins, except for enclitics.
"""
function accentuate(w::Word, boundary::Int, spec::AccentSpec)
    k = spec.kind
    k == ACC_NONE && return w
    k == ACC_ENCLITIC && return stripaccent(w)
    (k == ACC_FIXED || hasaccent(w)) && return w

    syls = syllables(w)
    isempty(syls) && return w
    if spec.limit > 0
        kept = filter(>(spec.limit), syls)
        isempty(kept) || (syls = kept)
    end
    stem_s = [s for s in syls if s <= boundary]
    end_s = [s for s in syls if s > boundary]

    if k == ACC_ENDING || (isempty(stem_s) && k != ACC_RECESSIVE && k != ACC_PENULT)
        target = isempty(end_s) ? [syls[end]] : end_s
        return recessive(w, target, AccentSpec(ultima_circumflex=spec.ultima_circumflex,
            contracted=spec.contracted, final_short=spec.final_short, allow_circumflex=spec.allow_circumflex))
    end

    if k == ACC_STEM || k == ACC_STEM_PREV
        ult = syls[end]
        longult = !isempty(end_s) && islong(w, ult; finalshort=spec.final_short)
        if k == ACC_STEM_PREV && length(stem_s) >= 2 && length(end_s) <= 1 && !longult
            pen = stem_s[end-1]
            circ = isempty(end_s) && spec.allow_circumflex &&
                   islong(w, pen; finalshort=false) && isshort(w, ult; finalshort=false)
            return setaccent(w, pen, circ ? CIRCUMFLEX : ACUTE)
        end
        s = stem_s[end]
        longpen = islong(w, s; finalshort=false)
        circ = false
        if length(end_s) == 1 && longpen && isshort(w, ult; finalshort=spec.final_short) && spec.allow_circumflex
            circ = true
        elseif !longult && length(end_s) != 2 && longpen && spec.stem_contracted
            circ = true
        end
        return setaccent(w, s, circ ? CIRCUMFLEX : ACUTE)
    end

    return recessive(w, syls, spec)
end
