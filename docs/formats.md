# Data and output formats

## Data tables

All tables are tab-separated with a header row. Greek is Unicode, and vowel
length is written with a combining macron or breve. Column lists are in
`SCHEMA` in `src/lexicon.jl`.

| Table | One row per |
|---|---|
| `classes` | inflection class, with family and part of speech |
| `lexemes` | dictionary entry: `id`, `lemma`, `pos`, `key` (the Morpheus lemma) |
| `stems` | inflecting stem |
| `endings` | ending of a class |
| `forms` | whole-word form (indeclinables, irregulars) |
| `roots`, `derivations` | verb root, and the rules that build its principal parts |
| `compounds` | attested compound verb (preverbs + base lexeme) |
| `preverbs`, `augments`, `crasis` | sound and surface rules |
| `links` | link from a lexeme to a lexicon URN |
| `short_defs` | LSJ URN and the concise definition shown before the full article |
| `verb_links` | verbal adjective linked back to its verb |

Ids are hashes of the source content, so reimporting the same data gives the
same ids. A lexeme id depends only on its Morpheus lemma.

`accent` takes `recessive` (default), `stem`, `stem-prev`, `ending`,
`penult`, `fixed`, `enclitic` or `none`. Features are written as in
`aor ind act 3 sg` or `masc/fem nom/acc pl`. Flags are listed in
`src/features.jl`.

### Additions

Tables placed in `data/editorial/` are loaded on top of `data/morpheus/`.
Use the same file names and columns. Columns you do not need may be omitted.
A `links.tsv` there adds lexicon links. The layer can add rows but cannot yet
change or remove imported ones.

## Output

### Dramaturg TSV (`--dramaturg`)

Six columns, no header: Unicode form, Beta Code form, Unicode lemma, Beta
Code lemma, LSJ URN, nine-character tag. Unicode input is echoed unchanged.
Analyses without an LSJ URN are left out unless `--keep-unlinked` is given.

### Full TSV (`--full`)

One row per analysis, feature combination and LSJ link.

| Column | Meaning |
|---|---|
| `token` | The input as given |
| `form` | The generated form that matched |
| `lexeme_id` | Stable lexeme id. For an unattested compound, the base id followed by `+` and the preverbs |
| `morpheus_lemma` | The original Morpheus lemma in Beta Code, with homograph number |
| `lemma` | Display lemma |
| `pos`, `features`, `postag` | Part of speech, readable features, nine-character tag |
| `lsj_urn` | Linked lexicon entry, or empty |
| `short_meaning` | Concise LSJ definition for that URN, or empty |
| `beta_form`, `dramaturg_lemma`, `beta_lemma` | The remaining columns of the Dramaturg row |
| `class`, `dialects`, `flags` | Inflection class, dialects, behavioral flags |
| `attested` | `0` for unattested compounds and provisional lemmata |
| `stem_id`, `rule_id` | The stem and ending that produced the form |
| `rules` | Sound rules and surface rewrites applied |
| `source` | Where the stem came from |
| `alias_lemmata` | Other Morpheus lemmata for the same lexeme or stem |
| `verb_lemmata` | Morpheus keys of the verbs a verbal adjective is formed from |

The six Dramaturg columns are `token`, `beta_form`, `dramaturg_lemma`,
`beta_lemma`, `lsj_urn` and `postag`.

## Migrating editorial choices

Dramaturg records an editor's choice as a token URN plus the six columns
above, and finds it again only when all six match. Corrected tags break that
match. A migration can work from the full TSV:

1. Look up the rows for the chosen form.
2. Keep an exact six-column match.
3. Otherwise keep rows with the same `lsj_urn`, the same `morpheus_lemma` or
   alias (ignoring the homograph number), and a compatible tag. Compatible
   means the same features, allowing a different part of speech, a missing
   person on pronouns, and a missing comparative.
4. Break ties with the homograph number Dramaturg kept in its Unicode lemma,
   then with the old part of speech.
5. Store the result as token URN, `lexeme_id`, features and `lsj_urn`, so
   later corrections to lemmata or tags do not break it again.
6. Send ambiguous and unmatched choices to an editor.

Lexicographic choices, such as hand-made rows that point to Dramaturg's
supplementary lexicon, can become rows in `data/editorial/links.tsv` keyed by
`lexeme_id`. Hand-made analyses can become rows in `data/editorial/forms.tsv`.

`carry_over` in `src/evaluation.jl` implements steps 1–4 for measurement.
Run `bin/evaluate.jl --editorial FILE` to measure a real index.
