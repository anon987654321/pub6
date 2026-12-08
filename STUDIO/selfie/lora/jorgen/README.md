# jorgen

Status: **BLOCKED**.

This directory has no approved source photographs, `consent.yml`, captioned
dataset, evaluation set, or pinned LoRA version. Do not render, train or upload
a likeness from a placeholder or an unverified source.

To unblock it, the operator needs to provide:

1. Rights-cleared source photographs with the subject's written consent.
2. A private `consent.yml` granting training, retention and likeness review.
3. A curated, captioned `dataset/` and an independent `evaluation/` set.
4. A trained and pinned `REPLICATE_MODEL`, reviewed against full-size references.

Until then, `selfie/lora/jorgen` stays a README and a status marker.
## Source audit — 2026-12-08

Four JPEGs were pulled from `origin/main` (`a80319bae3`):

- `36763424_10156457471804798_8310687277386825728_n.jpg` — 921×921, indoor headshot, black cap.
- `468149969_10162036203434798_4654280688853145808_n.jpg` — 1151×2048, indoor white T-shirt, upper body.
- `468166387_10162036233909798_2706652299916839924_n.jpg` — 1149×1149, indoor headshot, short mohawk.
- `468602935_10162144828224798_8606844425398275405_n.jpg` — 1600×1200, outdoor hoodie; stored rotated 90° and face is small.

All four appear to show the same adult, but this is not enough for a stable likeness
adapter: only three clean face views, inconsistent hair/lighting, and one rotated
environmental frame. Cropping the same four images to reach twelve would overfit
rather than broaden coverage. Status remains BLOCKED pending written consent,
rights evidence, and at least eight additional independent current photographs.
## Consent update — 2026-12-08

The operator requested and recorded an attestation on Jørgen's behalf in
`consent.yml`, with separate private evidence under `evidence/`. The four
source JPEGs were moved into the standard private `sources/` directory.

This resolves the consent-record blocker for generation and source processing.
The private descriptor and training plan are now present (`subject.env`,
`train.yaml`). Training remains blocked because there is no curated 12-image
dataset or training-dataset rights evidence; four source frames are not enough
for a reliable likeness adapter.
