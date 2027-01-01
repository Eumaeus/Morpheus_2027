# Morpheus2027

A morphological analyzer and generator for Ancient Greek, written in Julia.
It is a new engine that runs on data imported from
[Morpheus](https://github.com/PerseusDL/morpheus).

The imported lexicon covers the Dramaturg corpus: every inflection class that
has an ending table, indeclinables, and irregular whole forms. Two small
classes are still deferred (`irreg_decl3`, 14 entries, and `adverb`, 2).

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
`epic` and `doric` rank the named dialect first and keep the other analyses.
Guessed compounds are kept and marked `attested=0`. Custom profiles are TOML
files; see `profiles/lysias.toml`.

## Output and Dramaturg

`--dramaturg` writes the six-column TSV that Dramaturg.jl's `align_lemmata.jl`
produces, so it can replace the Morpheus, parsing and alignment steps.
`--full` writes a wider TSV with `lexeme_id`, the original Morpheus lemma,
dialects, provenance, the verb a verbal adjective is formed from, and the
LSJ short meaning of each link. Both are described in
[docs/formats.md](docs/formats.md).

When several Morpheus lemmata name the same compound, the displayed lemma is
the one that resolves to an LSJ entry. Analyses are linked to LSJ, and a
Morpheus homograph number selects the LSJ entry marked (A), (B), and so on,
where LSJ makes that distinction. Each linked analysis carries the concise
LSJ meaning from Dramaturg's `lsj_short_defs.tsv`. For `λέγω`, the reading
whose short meaning begins with "say" is listed first. Verbal adjectives are their own part of
speech, keep their LSJ link, and name the verb they come from. Comparatives
and superlatives, including irregular ones, carry degree `c` or `s`. The
nine-character tag still writes a verbal adjective as `a`, because that is
the letter AGDT and Dramaturg use.

## Results

Figures below are from the committed evaluation. Agreement ignores part of
speech and degree, because the Morpheus `-S` baseline prints neither.

| Measure | Lysias 1 | Dramaturg corpus |
|---|---|---|
| Agreement with Morpheus | 99.91% | 99.15% |
| Extra analyses | 3.46% | 5.63% |
| Forms analyzed | 99.9% | 99.66% |
| AGDT gold recall, lemma and tag | 99.54% | |

Most extra analyses are guessed compounds, which are kept and marked.

Details are in [results/](results/README.md). What is still missing is in
[docs/unhandled.md](docs/unhandled.md).

```
julia --project=. -e 'using Pkg; Pkg.test()'
julia -t auto --project=. bin/evaluate.jl
julia -t auto --project=. bin/evaluate.jl --corpus
```

## Data and licensing

The code is under the [MIT license](LICENSE). Imported data is kept in
separate directories, with provenance on every row. Each source's published
terms are noted beside it. The repository owner reports that Gregory Crane
and Neel Smith consider the Perseus stem library usable under the most
generous license; that conversation is the basis recorded here, and it does
not erase the published notices.

- [data/morpheus/](data/morpheus/README.md): lexicon and grammar tables from Morpheus (repository MPL 2.0; Perseus release CC BY-SA 3.0).
- [data/lsj-links/](data/lsj-links/README.md): links to LSJ and LSJ short definitions from Dramaturg.jl (LSJ "CC 3.0 NC-BY-SA").
- [baseline/](baseline/README.md): frozen Morpheus output and the AGDT treebank (AGDT CC BY-SA 3.0).
- [results/](results/README.md): output derived from the above.
