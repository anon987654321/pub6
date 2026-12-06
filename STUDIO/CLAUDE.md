# STUDIO — tree contract

STUDIO owns creative tools and their outputs. Apply the [MASTER constitution](../MASTER/constitution.yml),
the [agent instructions](../MASTER/AGENTS.md) and the [project guide](README.md).

From the repository root, use `ruby MASTER/bin/master check STUDIO` or
`ruby MASTER/bin/master fix STUDIO` with a local model. Keep creative tooling
with its owner: dilla, lora, postpro or replicate. Do not run heavy work on vm23.

Preserve source rights, consent, costs, original media and reproducibility.
A passing source check does not establish musical, photographic or rendered quality.

## Absolute rules that bind this tree

- **PRESERVE_FIRST** — never replace or delete earlier stills, films, sidecars,
  source photographs, datasets, weights or manifests. Generation is append-only.
- **ANTI_SIMULATION** — claims about renders, spend, consent or provider status
  need receipts (file content, SHA-256, command exit, JSON ledger). Absence is
  not success.
- **TRUTHFUL_STATUS** — a write receipt is not a likeness approval; a catalogue
  price is not an invoice; `NOT_REVIEWED` stays `NOT_REVIEWED` until a human
  reviews at full size.
- **VIPS_FIRST** — new image work uses libvips / ruby-vips. Do not introduce
  ImageMagick, RMagick or MiniMagick for new paths when libvips meets the need.
- **ONE_OWNER** — dilla, lora, postpro and replicate are the only code owners.
  Shared tests live under `replicate/test/`; do not invent a fifth owner or a
  second catalogue for the same fact.

## Surface applicability

Gallery HTML/CSS/JS and promo surfaces are judged for accessibility, typography
and usability as well as code. Consent, source-rights and spend ledgers are
core robustness surfaces: prefer refusal over invention when evidence is missing.
