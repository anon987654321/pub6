# Handoff — pub6, 2026-12-13

## State

- `main` = `9218478` (PR #74 merged). Branch `fix/all-trees` is merged.
- This handoff and `STUDIO/dilla/engine_v2.rb` are on the `dilla-v2` PR.
- The private LoRA data under `STUDIO/selfie/lora/merethe/` is ignored by git. Do not commit it or any API key.
- Tools installed outside the repo: Ruby 3.3.14 at `/workspace/.tools/ruby`, libyaml at `/workspace/.tools/libyaml`, `ffmpeg` (system), and a Python zip wrapper at `/workspace/.tools/zip-wrap` (`ZIP` env). `ksh` is absent; `sh` is available.
- The local model relay bridge is `/home/openhands/relay-host/serve_agent.py` when present. It talks to the local agent server at `http://127.0.0.1:60000` with `openhands_Default`. The old `/home/openhands/ruby` was removed; use `/workspace/.tools/ruby`.

## Repair state

- `master check MASTER RAILS OPENBSD STUDIO BIZ`: 216 findings — 13 MASTER, 26 OPENBSD, 177 STUDIO, 0 RAILS, 0 BIZ. Binary screenshots/fonts are unmeasured.
- PR #74 fixed: `MASTER/lib/master/cli.rb` `FLEET_TARGETS`; `OPENBSD/mirror/usr/local/bin/network-watch.sh` missing `$elapsed` argument; indentation in the import/prune/purge wrappers; dead `found_ruby` in `rails-task.ksh`. The `pub5-alert` strict-shell marker was reverted because the detector requires a status capture, not a comment.
- The full `master fix all` was attempted and blocked by repeated local agent-server `504 Gateway Timeout` on large contexts. Do not mass-refactor the 177 STUDIO `ruby_long_method` review thresholds; use scoped, per-file repairs and review each extraction.
- The remaining OPENBSD work is 3 `shell_strict_mode` and 23 `shell_batch_delete` findings. The batch deletes need explicit, reviewed deletion semantics.

## dilla v2

- New additive renderer: `STUDIO/dilla/engine_v2.rb`. It reads `STUDIO/dilla/data/dilla.json`, parses chord symbols, voice-leads a four-note Rhodes voicing, and renders filtered bass, pad, lead, synthetic drums, kick sidechain and a short stereo delay.
- Render: `ruby STUDIO/dilla/engine_v2.rb --progression blue_hour --bars 8 --out /tmp/dilla_v2.wav`
- `--list`, `--bars`, `--bpm`, `--seed`, `--drums`, `--groove`, `--kit`, `--out` are supported. The old `dilla.rb` is unchanged.
- The 8-bar test renders in about 18 s, 44.1 kHz stereo, 4.29 MB. Listening acceptance is still **NOT PERFORMED**; the technical render is not a quality verdict.
- Next: audition it, render all 14 `dilla.json` engine progressions (then the recovered catalogue), A/B against the old engine, and only then replace or merge. Add render tests and a catalogue command.

## LoRA / Replicate

- The Replicate token supplied by the operator returned **401 Unauthenticated** on `/v1/account`; no training started and no spend occurred. A valid token is required.
- `STUDIO/selfie/lora/merethe` is the Wenche subject (destination `anon987654321/wenche-flux`, trigger `MERETHE`). Its dataset was prepared from the staged `merethe-prepare-*` data: 12 images with captions, 700/600 permissions. `lora.rb validate --json` reports `training_ready=true`; the only warning is that the pinned model awaits human likeness review.
- Train when a valid token exists: `REPLICATE_API_TOKEN=... ZIP=/workspace/.tools/zip-wrap ruby STUDIO/selfie/train.rb --subject merethe --approve-spend-usd 15`. The standard is 1000 steps; the trainer is `replicate/fast-flux-trainer` at the pinned version.
- `johann` and `ragnhild` have 6 dataset images each and are blocked by `dataset_image_count` (minimum 12). Their `RETIRED.md` files say retraining is required after pruning; they need more rights-cleared source photographs.
- `jorgen` is blocked: no consent, no dataset, only four unverified images. It needs rights-cleared sources, a private `consent.yml`, a captioned dataset and an evaluation set.
- The `prepare.rb` zip step and the system `zip` binary are broken in this sandbox; `/workspace/.tools/zip-wrap` is the working substitute. The Merethe dataset was published manually from `.cache/merethe-prepare-20261213-744-c5sel3/dataset`. Do not lower the 12-image quality floor to force the other subjects.

## Credentials

- GitHub operations use `GH_TOKEN`/`GITHUB_TOKEN`; do not print them.
- The Replicate key is invalid; request a new one from the operator. Never write the token into the repo, a dataset, or a handoff.
