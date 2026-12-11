# Selfie subjects

A likeness belongs to a person.

Each directory represents one private subject. Keep source photographs,
`consent.yml`, evidence, captions, datasets, evaluation holdouts, weights,
ledgers and `out/` local, not in Git by default. Before rendering or
uploading, verify subject consent and rights for the exact action.

Git does not preserve private modes. Restore them locally before validation:

    rake -f STUDIO/repligen/Rakefile secure

This grants no consent or training authority and uploads nothing.

- `johann` — trained subject LoRA, likeness reviewed.
- `ragnhild` — trained subject LoRA, likeness reviewed.
- `wenche` — reference-photograph route; no trained LoRA. The four curated
  references are the subject evidence for `google/nano-banana-2.1`.
- `merethe` — retained legacy subject and its preparation tooling.
- `jorgen` — blocked. No approved source photographs, consent record, dataset
  or pinned LoRA are present yet.

Public final stills, promo cuts, the generator and its guide live in
`STUDIO/selfie/`.
