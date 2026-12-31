# Morpheus-derived lexicon

These tables were converted from the Greek stem library of Morpheus by
`bin/import.jl`. They are **not** covered by the MIT license of this
repository's code.

## Source

- Repository: [perseids-tools/morpheus](https://github.com/perseids-tools/morpheus),
  commit `ab6898ffed335fc6169fa02c9940657a9b5a78e0`.
- Upstream: [PerseusDL/morpheus](https://github.com/PerseusDL/morpheus),
  Perseus Digital Library, Tufts University. Morpheus was created by
  Gregory Crane with contributions from Joshua Kosman, Neel Smith and others.
- Every row has a `source` column naming the file, and usually the line, it
  came from. Paths under `stemlib/Greek/` are written without that prefix.

| Table | Morpheus source |
|---|---|
| `classes.tsv` | `rule_files/stemtypes.table` |
| `lexemes.tsv` | lemmata in `steminds/`; `source` lists the `stemsrc/` files that mention them |
| `stems.tsv`, `forms.tsv`, `roots.tsv` | `steminds/nomind`, `steminds/vbind` |
| `endings.tsv` | `endtables/ascii/*.asc` |
| `derivations.tsv` | `derivs/ascii/*.asc` |
| `compounds.tsv` | `stemsrc/vbs.cmp.ml` |
| `preverbs.tsv` | `rule_files/raw_preverbs.table` |
| `augments.tsv` | tables in `src/morphlib/augment.c` |
| `crasis.tsv` | tables in `src/anal/checkcrasis.c` and `src/anal/docrasis.c` |

Changes made: Beta Code was converted to Unicode, labels were renamed,
duplicate rows were dropped, ids were added, and part of speech was assigned
from the inflection class. `import-report/` lists what was left out.

## Terms

The source repository is released under the Mozilla Public License 2.0
(copy in `LICENSE-MPL-2.0`) and states no separate terms for the data. These
tables are distributed under the same license.

The upstream Perseus release states that, unless otherwise indicated, its
contents are under CC BY-SA 3.0 US and that modifications should be offered
to Perseus. Which terms govern the stem library has not been confirmed with
Perseus.

## Regenerating

```
julia --project=. bin/import.jl /path/to/morpheus \
  --lsj /path/to/Dramaturg.jl/source-data/dictionaries/lsj_index_beta.tsv
```

Do not edit these files by hand. Put additions in `data/editorial/`.
