# Retired training frames

On 2026-12-08 the burst/selfie frames `a_photo_of_ragnhild_02` through
`a_photo_of_ragnhild_10` were removed from `dataset/`. They carry a
Snapchat-style filter that changes the subject's likeness. The local copies
are quarantined under `out/retired-burst-*` and are not committed.

The local copies live in the existing ignored `out/` directory, not a new folder.
The remaining training images are `11`, `13`, `14`, `15`, `16` and `17`.
The currently published LoRA was trained before this removal and therefore
still reflects the retired frames; retraining is required to correct likeness.
