# Restored subject material — 2026-12-17

Staged at `STUDIO/__TMP_SOURCE`, self-ignored so git never sees it.

Staging area for everything recovered from the `pub4` / `pub5` history and from
tommervik.no. Nothing here is installed: `STUDIO/selfie/lora/` still holds only
its tracked files, so no pipeline sees these sources until you move them.

The `.gitignore` inside this directory contains `*`, so git ignores the whole
tree — nothing here can be committed by accident. Keep it that way.

## Install

    cd STUDIO/selfie/lora
    mv ../../__TMP_SOURCE/ragnhild/* ragnhild/
    mv ../../__TMP_SOURCE/johann/*  johann/
    mv ../../__TMP_SOURCE/wenche/*  wenche/   # mkdir wenche first

Then `chmod 700` the subject directories and `chmod 600` every file — the
consent gate refuses a tree that is group- or world-readable.

## ragnhild

- `sources/selfie.jpg` plus 26 frames from two grok clips, interleaved
  `frame-01-v1` … `frame-26-v2`. `sources/SOURCES.md` has the commit SHAs.
- `weights/ragnhild_legacy_sdxl/ragnhild_legacy.safetensors` — the old SDXL
  LoRA, rank 16, 12.4 MB. Archival: local weights also need
  `weights/<model>/replicate_training.json` and a current review receipt.
- `out/meta.json`, `out/ragnhild-aitoolkit-config.yaml` (old ai-toolkit job),
  `out/subject.env.recovered` (the pub4 pins, **stale**: its descriptor lacks
  the "in her forties" wording the current `lora_craft_test` expects, which is
  why it is not installed as `subject.env`).
- `consent.yml` + `evidence/` — signed 2026-12-17 on the operator's
  instruction, covering all seven subject scopes and six source scopes across
  `subject_sources`, `training_dataset` and `evaluation_photographs`. Validates
  for generation, training, likeness review, publication and distribution.
  Likeness review itself is still `NEVER_REVIEWED`.

## johann

- `sources/` — seven photographs, three at full phone resolution. See
  `sources/SOURCES.md`, including the impostor quarantined in
  `out/not-johann-legacy-01.jpg`.
- `consent.yml`, `evidence/`, `subject.env`, `ledger.jsonl`,
  `replicate_training.json` — the real record, recovered from `pub5` and
  extended 2026-12-17 with `subject_sources`, `evaluation_photographs` and
  `likeness_review`. All five actions validate.

## wenche

- `sources/` — five published portraits from tommervik.no with URLs and dates
  in `sources/SOURCES.md`. Excluded images are listed there too.
- `consent.yml` + `evidence/` — signed 2026-12-17 on the same terms as
  ragnhild's. Five photographs, four face-on, is below the training minimum
  regardless of consent.

## Why it is staged rather than installed

Installing changes behaviour: the reference fallback starts resolving these
images, the consent gate starts reading these records, and a descriptor test
stops skipping. The records are signed and validate in place, so installing is
now a move rather than a rewrite — but it is still a decision, because the
moment these files sit in `STUDIO/selfie/lora/` the pipeline treats the
likenesses as cleared for use.

## Likeness reviews are deferred, not forgotten

Decided 2026-12-17: no review pass for now, and no provider calls to produce
one. `Quality.approval_status` therefore reads `NEVER_REVIEWED` for ragnhild and
wenche and `UNREVIEWED_VERSION` for johann, and `--check-model` keeps refusing
all three. That refusal is the gate working as designed — it is not a defect to
route around, and a loosened check is not a substitute for a reviewed render.
