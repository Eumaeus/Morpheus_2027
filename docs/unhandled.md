# What the importer and engine do not handle yet

The full, machine-readable lists are in `data/morpheus/import-report/`.
Figures are for the full import (`bin/import.jl --classes all`).

## Deferred inflection classes

Two classes have no ending table and stay deferred
(`deferred-classes.tsv`): `irreg_decl3` (14 entries) and `adverb` (2).
Their whole forms that Morpheus stores as `indeclform` are imported.

## Skipped entries

| Reason | What it is |
|---|---|
| Nominal stem in the verb index | Verbal adjectives and nouns filed under a verb lemma. The adjective keeps its own lemma from the nominal index. These verb-index stems are used only to link the adjective back to the verb. |
| Nominal derivation from verb roots | Rules that build nouns and adjectives from verb roots. They are not generated as verb forms. A root plus a nominal suffix that matches an adjective stem becomes a verb link. |
| Compound whose base verb is absent | Bases missing from the verb index, or spelled differently from the base lemma. |
| Unknown class | Entries with no class, mostly personal names. |
| Non-Greek or malformed lemma | Editorial brackets, Latinized names, damaged records. |
| Compound without a preverb | Lines in the compound list that only repeat a lemma. |
| Preverb variant not supported | Apocope (ἀμ-, κατ-), dissimilation (ἀμπέχω), and dialect shapes such as ἐνί, παραί, ποτί, πεδά. |
| Unsupported preverb in compound | Non-standard first elements. |
| Unreadable form, malformed entry, other | Damaged records, derivation suffixes that begin with iota subscript, one crasis rule. |

Counts are in `import-report/summary.tsv`.

## Comparison and verbal adjectives

Irregular comparative and superlative stems, and lemmata whose LSJ head says
"Comp. of" or "Sup. of", carry degree. A comparative that LSJ mentions only
inside another entry is not retagged from that mention.

Verbal adjectives are linked to a verb when a verb-index stem, a derivation,
or an LSJ parenthesis identifies the verb. Adjectives in -τός with no such
evidence stay ordinary adjectives.

## LSJ linking

A lexeme with no LSJ headword stays unlinked. Most of those are proper names.
Where LSJ marks homographs and Morpheus does not number the lemma, every
candidate entry is kept. Where Morpheus has more numbers than LSJ has
letters, the extra number is linked to the last lettered entry. For λέγω
that places le/gw3 (say) on λέγω (B), because LSJ treats "say" as a sense of
(B) rather than as its own entry.

-τέος forms link to the LSJ headword in -τέον when LSJ has no separate -τέος
entry.

## Gaps in the engine

- Poetic and dialect preverb shapes, chiefly apocope and unassimilated preverbs.
- Some crasis and prodelision combinations with short words.
- Latin.

Agreement with Morpheus is measured in [results/](../results/README.md).

## Behavior inherited from Morpheus

- A stem and an ending from incompatible dialects still combine. The result is flagged `dialect_conflict`. Dialect profiles rank these last and keep them.
- η suffixes in derivation are allowed after ε, ι and ρ in every dialect.
- Unmarked α, ι, υ in the penult count as short for accent.
- Crasis does not require agreement with the article unless the profile sets `crasis_agreement`.
- Elision accepts both aspirated and unaspirated final stops.
- Guessed compounds are returned, marked unattested, and ranked after attested analyses.
