# Evaluation data

The files in this directory are **not** covered by the MIT license of this
repository's code. Each set keeps the terms of its source.

## `morpheus/`

Raw output of the Morpheus analyzer from the Docker image
`perseidsproject/morpheus:v1.0.4`, run as `MORPHLIB=stemlib bin/cruncher -S`
(and `-S -d` for the `-d` files).

| File | Contents |
|---|---|
| `vocab.txt` | The 137,041 distinct Beta Code forms in Dramaturg.jl's vocabulary files |
| `cruncher.txt.gz`, `cruncher-d.txt.gz` | Output for `vocab.txt`. Morpheus prints nothing for forms it cannot analyze, so 134,060 appear |
| `lysias1-vocab.txt`, `lysias1.txt`, `lysias1-d.txt` | The same for Lysias 1 |
| `agdt-lysias1.txt` | Output for the distinct forms in the AGDT file below |

Terms: the analyzer and its data come from perseids-tools/morpheus (MPL 2.0,
see `data/morpheus/README.md`). The word lists were collected from
[Eumaeus/Dramaturg.jl](https://github.com/Eumaeus/Dramaturg.jl) at commit
`0081cf01f413655d02dd7fd8af1b0fdb9ce58d4c`, whose morphology collection is
marked "CC 3.0 NC-BY-SA".

## `agdt/`

`tlg0540.tlg001.perseus-grc1.tb.xml` is an unmodified copy from
[PerseusDL/treebank_data](https://github.com/PerseusDL/treebank_data), commit
`bf4334f0af5e13d16b04c1cccd6237e683ac6f5f`. Annotated by Vanessa Gorman.
Copyright 2014 The Perseus Digital Library, Tufts University. Licensed under
[CC BY-SA 3.0 US](https://creativecommons.org/licenses/by-sa/3.0/us/).

## `dramaturg/`

`lysias1-choices.tsv` holds stand-in editorial choices made by
`bin/simulate-choices.jl`. Each row is an AGDT token id, the six columns of
the matching row from Dramaturg's `Lysias_1_triplets_lemmata.tsv`, and the
Morpheus class. It derives from Dramaturg's morphology collection
("CC 3.0 NC-BY-SA") and from the AGDT file above.
