# STUDIO

The source root has four code owners. `dilla/` owns music and RG-69, `lora/`
owns subjects and the selfie gallery, and `postpro/` owns image and film
processing. `replicate/` owns the shared runtime, CLI, checks and Replicate
client. The Ruby test suite lives under `replicate/test/`.

> **pub6 paths:** There is no nested `MASTER/` tree. See [PATHS.md](PATHS.md),
> [CLAUDE.md](CLAUDE.md), and [cargo/README.md](../cargo/README.md).
> Constitutional core: [constitution.yml](../constitution.yml),
> [AGENTS.md](../AGENTS.md).

**STUDIO owns the music, image and video tools** for this workspace. Its tracked
source travels with the full-repository checkout on vm23; production release can
run STUDIO's check and test suite on the workstation before deployment. STUDIO
does not have a separate vm23 service target; renders, datasets, source
photographs and other private working output remain local. Dilla, Postpro,
photograph, Replicate and the private LoRA tools live here. Call them through
`STUDIO/` entrypoints (for example `replicate/bin/studio`); do not look for
compatibility symlinks under a nested `MASTER/tools/` path.

Project notes preserve provenance, source rights, consent, reproducibility
and the limits of each result. Their prose follows the shared editorial
standard in [AGENTS.md](../AGENTS.md), without flattening the voice of the
creative work.

## The tools

- `dilla/` — Ruby-only music engine, canonical music data, spectral reference
  analyzer, and Ableton Live Set recovery (`dilla/dilla.rb`, `dilla/lib/als*.rb`).
  Unified CLI: `replicate/bin/studio` exposes `dilla`, `postpro`, subject-aware
  `lora`, consent-gated `photograph`, publication-gated `gallery` / `promo`, and
  `ableton inventory|export|midi`. Generated output is **append-only**.
- `dilla/rg69/rg69.html` — RG-69 browser beat machine, one self-contained page
  (inline style/script; Tone.js vendored under `dilla/vendor/tone/`).
- `lora/selfies/` — selfie gallery (Swiper vendored under `lora/vendor/swiper/`),
  built from generated `manifest.js` via `lora/selfies_gallery.rb`. Publication
  consent and source-rights evidence required per subject; media stays local.
- `lora/photograph.rb` / `lora/idea_picture.rb` — still and film generation with
  explicit engine flags, MiniMax H3 budgets (`STUDIO_VIDEO_CALL_CAP_USD` /
  `STUDIO_VIDEO_BUDGET_USD` lower ceilings only), schema preflight before paid
  calls, and private `.mp4.json` receipts (SHA-256 bound; visual review remains
  `NOT_REVIEWED`).
- `replicate/client.rb` — `Studio::ReplicateClient` (version-aware schema, bounded
  transfers, subject-bound train/upload). Consent gate: `lora/consent.rb`.
  This client is STUDIO-owned; the constitutional runtime has its own policies.
- `lora/` — subject descriptors and private training plans.
  `replicate/bin/studio lora` opens the subject-aware menu. Natural-language
  readiness / profile / preflight / review requests from `bin/master` should call
  this CLI's typed API rather than inventing flag chains.
  Quality gate (read-only): `ruby STUDIO/lora/lora.rb quality --json`.
  Training: `ruby STUDIO/lora/train.rb --all --approve-spend-usd 5.00` (explicit
  ceiling mandatory). Candidate review can incur provider charges; settings-only
  profile comparison must not start predictions.
  After rendering, constitutional repair over this tree is:

  ```sh
  bin/master check STUDIO
  bin/master fix STUDIO    # when a model is configured
  ```

  (replaces the old `MASTER/bin/fix-here STUDIO --lane all` path.)

  `replicate/bin/studio lora validate [--json]` — read-only profile audit.
  `replicate/bin/studio lora recover` — dry-run first; apply only with consent
  and source-rights evidence.
- `lora/judge.rb` — whole-frame texture / highlight / tonal proxies; not a
  substitute for full-size human review.

Subject-specific consent, evaluation sets, spend ledgers, and wardrobe prompt
direction remain as implemented under `lora/`; see scripts and private
`subject.env` files. Identity judgment stays human.

## Shared surfaces

- `output_paths.rb` — where generated output may land (absolute; must not collide
  with the checkout).
- `replicate/subprocess.rb` — shared child-process helper.
- `dilla/analog_core.rb` — seeded filtered-noise source for Dilla / Postpro.

## Outbound provider transport

`Studio::ReplicateClient` owns API requests and prediction asset downloads:
HTTPS/443, host allowlist, resolve all A/AAAA and reject non-global answers,
pin `Net::HTTP#ipaddr`, keep hostname for TLS, disable env proxies, byte caps,
monotonic deadlines, no redirect following. Do not turn a provider URL into an
unrestricted fetch.

## Operator workflow

```sh
replicate/bin/studio doctor          # read-only local readiness (--json ok)
bin/master check STUDIO              # constitutional / hygiene detectors
bin/master fix STUDIO                # optional model-backed repair
```

`doctor` checks Ruby baseline, entrypoints, output-path safety, LoRA profile
structure, optional media executables, and index/private-path hygiene. A shallow
clone is INCONCLUSIVE rather than reported clean. It makes no provider calls and
does not upload, render, modify consent, or rewrite Git history.

Keep private review artefacts local. Screenshot or contact-sheet review is only
complete when those local artefacts exist.
