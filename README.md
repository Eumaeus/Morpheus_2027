# Morpheus2027

A morphological analyzer and generator for Ancient Greek, written in Julia.
It is a new engine that runs on data imported from
[Morpheus](https://github.com/PerseusDL/morpheus).

This first milestone covers Lysias 1: indeclinables, pronouns, irregular
whole forms, and the twenty inflection classes most frequent in that speech.

## Quick start

Requires Julia 1.10 or later. There are no external package dependencies.

```
julia --project=. bin/analyze.jl ἀνθρώπου ἔλυσα κἀγώ
julia --project=. bin/generate.jl λύω aor ind act
julia --project=. bin/analyze.jl --file words.txt --dramaturg out.tsv --full full.tsv
```

Input may be Unicode or Beta Code. `--debug` lists rejected candidates.

```julia
using Morpheus2027

L = load_lexicon()
A = Analyzer(L)
analyze(A, "ἀπέλυσα"; profile="attic")
generate(L, "λύω"; tense=:aorist, mood=:infinitive)
```

## How it works

The analyzer finds candidate stems and endings without looking at accents,
generates each candidate in full, and keeps those that match the input.

| File | Role |
|---|---|
| `src/orthography.jl` | Letters with separate diacritics; Unicode and Beta Code |
| `src/features.jl` | Grammatical features, dialects, flags |
| `src/lexicon.jl`, `src/tables.jl` | Data model and loader |
| `src/accent.jl` | Accentuation from an explicit specification |
| `src/phonology.jl` | Augment, reduplication, preverb joining |
| `src/generator.jl` | `generate` |
| `src/analyzer.jl` | Candidate index and search |
| `src/variants.jl` | Elision, crasis, prodelision, spelling variants; `analyze` |
| `src/profiles.jl` | Dialect profiles |
| `src/output.jl` | Tags and exporters |
| `src/importer.jl` | Conversion of the Morpheus stem library |
| `src/baseline.jl`, `src/evaluation.jl` | Comparison with Morpheus and AGDT |

## Profiles

`all` (the default) accepts everything, as Morpheus does. `attic`, `ionic`,
`epic` and `doric` filter by dialect, and `attic-ranked` lists other dialects
last. Custom profiles are TOML files; see `profiles/lysias.toml`.

## Output and Dramaturg

`--dramaturg` writes the six-column TSV that Dramaturg.jl's `align_lemmata.jl`
produces, so it can replace the Morpheus, parsing and alignment steps.
`--full` writes a wider TSV with `lexeme_id`, the original Morpheus lemma,
dialects and provenance. Both are described in [docs/formats.md](docs/formats.md),
along with a plan for migrating Dramaturg's editorial choices.

Part of speech comes from the inflection class. Two-termination adjectives
are tagged as adjectives, pronominal adjectives as pronouns, and adverbial
forms of adjectives as adverbs. Comparatives carry the degree `c`.

## Results

| Measure | Lysias 1 | Dramaturg corpus |
|---|---|---|
| Agreement with Morpheus in imported classes | 100% | 99.16% |
| Extra analyses | 0.25% | 0.33% |
| Forms analyzed, overall | 92.8% | 85.7% |
| AGDT gold recall, all tokens (Morpheus 99.0%) | 94.9% | |
| AGDT gold recall, imported classes | 99.7% | |

Details are in [results/](results/README.md). What is still missing is in
[docs/unhandled.md](docs/unhandled.md).

```
julia --project=. -e 'using Pkg; Pkg.test()'
julia -t auto --project=. bin/evaluate.jl
julia -t auto --project=. bin/evaluate.jl --corpus
```

## Data and licensing

The code is under the [MIT license](LICENSE). Imported data is kept in
separate directories under the terms of its sources, with provenance on
every row:

- [data/morpheus/](data/morpheus/README.md): lexicon and grammar tables from Morpheus (MPL 2.0).
- [data/lsj-links/](data/lsj-links/README.md): links to LSJ from Dramaturg.jl (CC BY-NC-SA 3.0).
- [baseline/](baseline/README.md): frozen Morpheus output and the AGDT treebank.
- [results/](results/README.md): output derived from the above.
