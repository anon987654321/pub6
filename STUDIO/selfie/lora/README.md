# Selfie subjects

Each directory under this file is one private subject. Source photographs,
`consent.yml`, evidence, captions, datasets, evaluation holdouts, weights,
ledgers and `out/` stay local; do not add them to Git by reflex. The subject
must grant the action at hand, and the source rights must cover it, before a
render or upload.

Git does not preserve directory modes. After a fresh checkout, restore the
private tree's owner-only permissions once:

    rake -f STUDIO/repligen/Rakefile secure

`rake check` refuses to proceed until every subject directory and descriptor
is owner-only.

- `johann` — trained subject LoRA, likeness reviewed.
- `ragnhild` — trained subject LoRA, likeness reviewed.
- `wenche` — reference-photograph route; no trained LoRA. The four curated
  references are the subject evidence for `google/nano-banana-2.1`.
- `merethe` — retained legacy subject and its preparation tooling.
- `jorgen` — blocked. No approved source photographs, consent record, dataset
  or pinned LoRA are present yet.

The public final stills and promo cuts live one level up in `STUDIO/selfie/`.
The generator and its documentation live in the parent directory.
