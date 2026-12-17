# Ragnhild sources

Recovered 2026-12-17 from the history of `anon987654321/pub4`, which still
carries the frames the retired dataset was cut from. Every file below is the
exact blob from that history; nothing was resized or re-encoded.

| Local file | Origin in pub4 | Commit |
| --- | --- | --- |
| `selfie.jpg` (574x1024) | `DEPLOY/repligen/lora/ragnhild/sources/selfie.jpg` | `c1db8c0` |
| `additional/frame-NN-v1.jpg` (13) | `MASTER/tools/repligen/lora/ragnhild/.cache/frames/grok-video-65b87ee9-…/frame_*.jpg` | `b381f00` |
| `additional/frame-NN-v2.jpg` (13) | `MASTER/tools/repligen/lora/ragnhild/.cache/frames/grok-video-fcc56478-…/frame_*.jpg` | `b381f00` |

Both videos contributed 151 extracted frames; every twelfth frame was kept, so
the set spans both clips instead of stacking near-identical neighbours. The two
clips are interleaved in the file names (`frame-01-v1`, `frame-02-v2`, …)
because the reference fallback reads the first four sorted files: numbered per
clip, all four would have come from the same clip and the same moment.

Also recovered, outside `sources/`:

- `weights/ragnhild_legacy_sdxl/ragnhild_legacy.safetensors` — the SDXL LoRA
  from `STUDIO/lora/ragnhild/weights/` (`9676c0d`), rank 16. It predates the
  retirement, so it still carries the filtered likeness the retired burst
  frames taught it.
- `subject.env` — the model pins from `STUDIO/lora/ragnhild/subject.env`
  (`9676c0d`).
- `out/ragnhild-aitoolkit-config.yaml` — the old ai-toolkit job file from
  `STUDIO/lora/ragnhild/train.yaml` (`9676c0d`). Kept as provenance only: the
  live `train.yaml` in this checkout is the current standard schema.
- `out/meta.json` — the training metadata (`c1db8c0`).

## Read `RETIRED.md` first

Frames `02`–`10` of the retired burst carried a Snapchat-style filter that
changed the likeness; they were quarantined rather than kept. None of them is
in this set. The surviving reference frames were `11`, `13`–`17`.

## Consent and review

`consent.yml` is signed as of 2026-12-17: an operator attestation covering
likeness generation, provider processing, training, retention, likeness review,
publication and distribution, with source rights for `subject_sources`,
`training_dataset` and `evaluation_photographs`. It validates for all five
actions.

What is still absent is the likeness review. `Quality.approval_status` reports
`NEVER_REVIEWED`, and the recovered weights need a fresh review before any
render is treated as approved. There is no `dataset/` either: training rebuilds
it from these sources.
