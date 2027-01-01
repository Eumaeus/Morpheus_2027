"""
    Morpheus2027

Analysis by synthesis for Ancient Greek.
"""
module Morpheus2027

using Unicode
using SHA
using TOML

export Word, Letter, parse_beta, to_beta, parse_unicode, to_unicode, parse_greek
export Features, feature_string, values_of, expand, dialect_string, flag_string
export Lexicon, load_lexicon, load!, find_lexemes
export Generated, generate, lemma
export Profile, profile, load_profile, ALL_DIALECTS
export Analyzer, Analysis, analyze, analyze_all, first_short_meaning
export postag, postags, dramaturg_rows, write_dramaturg, write_full
export read_baseline, read_debug_baseline, read_agdt, compare, score_gold, carry_over

include("orthography.jl")
include("features.jl")
include("accent.jl")
include("tables.jl")
include("lexicon.jl")
include("phonology.jl")

include("generator.jl")
include("profiles.jl")
include("analyzer.jl")
include("variants.jl")
include("output.jl")
include("importer.jl")
include("baseline.jl")
include("evaluation.jl")

end
