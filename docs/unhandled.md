# What the importer and engine do not handle yet

The full, machine-readable lists are in `data/morpheus/import-report/`.
Figures are for the twenty classes imported in the first milestone.

## Deferred inflection classes

116 classes with 29,420 entries were left for the next stage
(`deferred-classes.tsv`): 64 noun classes (20,351 entries), 21 adjective
classes (8,237), 30 verb classes (830) and one indeclinable class. Verb
counts understate their weight, because each derivation rule serves many
roots.

The classes that would add the most coverage over the Dramaturg corpus
(`results/corpus/missing-classes.tsv`):

| Class | Example | Morpheus analyses in the corpus |
|---|---|---|
| `hs_es` | ἀληθής | 4,097 |
| `ew_fut` | μενῶ | 2,224 |
| `ma_matos` | πρᾶγμα | 2,196 |
| `a_hs` | θάλαττα | 2,108 |
| `aw_fut` | ἐλῶ | 1,975 |
| `eus_ews` | βασιλεύς | 1,454 |
| `is_idos` | ἐλπίς | 1,345 |
| `aor2_pass` | ἐφάνην | 1,190 |
| `n_nos` | δαίμων | 1,019 |
| `perfp_g`, `perfp_d`, `perfp_p`, `perfp_s`, `perfp_n`, `perfp_l` | πέπραγμαι | 2,848 together |
| `ami_pr`, `emi_pr`, `omi_pr`, `umi_pr` | ἵστημι, τίθημι, δίδωμι, δείκνυμι | 2,039 together |
| `fut_perf` | λελύσομαι | 786 |

`bin/import.jl --classes all` reads every class, but the engine has only
been checked on the imported twenty. Expected work for the rest:

- Third-declension nouns and adjectives: euphony at the stem boundary
  (φύλακ-σι > φύλαξι) and the accent of monosyllabic stems.
- -μι verbs and root aorists: their own accent rules and vowel alternation.
- Consonant-stem perfects: assimilation of the stem consonant to the ending.
- Contracted futures and second aorists: probably little beyond the tables.

## Skipped entries

650 entries were skipped (`skipped.tsv`).

| Reason | Count | What it is |
|---|---|---|
| Nominal stem in the verb index | 285 | Verbal adjectives and nouns filed under a verb lemma, such as ἁλωτός under ἁλίσκομαι. 202 are `os_on` and 56 `hs_es`. Needs a decision on their lemma. |
| Nominal derivation from verb roots | 70 | Rules that build nouns and adjectives from verb roots (-τος, -σις, -τήριον). Same decision. |
| Compound whose base verb is absent | 69 | About 20 have a -μι base found only in deferred classes, and 16 have a hyphenated base (`eu)-doke/w`). Others differ in spelling (`qrw/skw` for `qrw/|skw`). |
| Unknown class | 63 | Entries with no class, mostly personal names (`*)ameino :*)ameinokle/os:masc:suff_acc`). |
| Non-Greek or malformed lemma | 58 | Half contain editorial brackets (`&lt;e&gt;`). The rest are Latinized, hyphenated or damaged names. |
| Compound without a preverb | 49 | Lines in the compound list that only repeat a lemma. |
| Preverb variant not supported | 34 | Apocope (ἀμ-, κατ-), dissimilation (ἀμπέχω), and dialect shapes such as ἐνί, παραί, ποτί, πεδά. |
| Unsupported preverb in compound | 9 | Non-standard first elements (`e)mped-orke/w`). |
| Unreadable form, malformed entry, other | 11 | Damaged records, two Doric derivation suffixes that begin with iota subscript, one crasis rule. |

## Labels kept only as notes

`labels.tsv` lists descriptive labels that are carried in the `notes`
column and do not affect generation: `geog_name`, `diminutive`, `a_priv`,
local dialects (`laconia`, `boeotia`), period and frequency (`late`,
`rare`), and author tags (`*hdt.`). `irreg_comp` and `irreg_superl` block
regular comparison and are otherwise kept as notes, so the degree of an
irregular form such as ἁπλούστερος is not tagged.

## Gaps in the engine

Across the corpus 2,257 of 268,994 Morpheus analyses in scope are missed
(`results/corpus/differences.tsv`). About half (1,220) involve poetic or
dialect preverb shapes, chiefly apocope (413) and unassimilated preverbs
(221). The weakest classes are `evw_pr` (92.8%), `prep` (95.9%) and
`perfp_vow` (96.8%).

- Poetic and dialect preverb variants, listed above.
- Reduplication of some clusters. The derived stem of κτέομαι gets only
  ἐκτ-, so its κέκτημαι is missed, and stems in μν- are reduplicated where
  Morpheus augments.
- Some crasis and prodelision combinations with short words (`ka)n`, `'f'`).
- Irregular verb forms in classes whose endings are deferred. All 65 such
  analyses in Lysias 1 are found; in the corpus about 90% of `irreg_mi` and
  `ath_secondary` are.
- Latin.

Of the 903 extra analyses, 382 involve elision and 210 crasis. Many of these
appear because the reading Morpheus preferred lies in a deferred class, so
the fallback rewrites run.

## LSJ linking

Of 99,331 lexemes, 78,868 link to LSJ exactly, 3,115 link only without
diacritics, and 17,348 have no link. 906 have more than one candidate. In
Lysias 1 the unlinked lemmata include Ἐρατοσθένης, καίτοι, ἀποθνήσκω and
ἀκριβῶς, which Dramaturg also leaves unlinked. Homographs such as λέγω1–3 all receive the same link.

## Behavior inherited from Morpheus

To keep agreement measurable, the default profile reproduces several
Morpheus behaviors. Each is visible in the output and can be filtered.

- A stem and an ending from incompatible dialects still combine. The result
  is flagged `dialect_conflict`.
- η suffixes in derivation are allowed after ε, ι and ρ in every dialect.
- Unmarked α, ι, υ in the penult count as short for accent.
- Crasis does not require agreement with the article unless the profile sets
  `crasis_agreement`.
- Elision accepts both aspirated and unaspirated final stops.
- Unaugmented past tenses are tried for every form.
