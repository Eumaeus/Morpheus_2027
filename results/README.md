# Results

Committed output of `bin/evaluate.jl` and `bin/analyze.jl`. The files derive
from the data in `data/` and `baseline/` and carry the terms of those sources
(see `data/morpheus/README.md`, `data/lsj-links/README.md` and
`baseline/README.md`). The Lysias 1 word forms come from Dramaturg.jl's
`lysias-1.cex` (W. R. M. Lamb's edition), marked "CC Share Alike".

| File | Contents |
|---|---|
| `*/summary.md` | Headline figures |
| `*/by-class.tsv` | Agreement and extra analyses per inflection class |
| `*/differences.tsv` | Every disagreement with Morpheus |
| `*/missing-classes.tsv` | Morpheus analyses in classes not yet imported |
| `lysias1/gold-misses.tsv` | AGDT tokens whose gold analysis was not found |
| `lysias1/carry-over*.tsv` | Editorial choices that did not match exactly |
| `lysias1/analyses.tsv` | Full output for the Lysias 1 vocabulary |
| `lysias1/dramaturg.tsv` | Six-column Dramaturg output, with side files for unanalyzed words and unlinked lemmata |

Regenerate with:

```
julia -t auto --project=. bin/evaluate.jl
julia -t auto --project=. bin/evaluate.jl --corpus
```
