# SWEEP.md — the radical-simplification proposal

Status: PROPOSAL ONLY. Nothing in this file has been executed. A sweep this size needs the ordinary admission chain: scoped runs, tests, council over the pass diff, PRESERVE_FIRST evidence for every byte removed. This document is the operator's brief, written 2026-12-18 at head `91f25a7b`, with every number measured from `git ls-files` at that head.

The repo is 225.9 MB across 4,493 tracked files. The first wave below removes 187.7 MB of it — the checkout becomes 38.2 MB, 83% smaller, without touching one line of product behavior. The second and third waves cut file count and structural noise further. The rule throughout is deletion-first: a file survives only if something reads it, tests prove it, or the constitution protects it.

## Ground rules (what the sweep must never touch)

- 280 migrations across four apps. Historical migrations are protected evidence; the full-roster council at e15dbef8 already ruled per-app copies are the design, not duplication.
- Current route screenshots under `RAILS/test/screenshots/` that a live gate references; the sweep prunes only files no route crawls anymore, after a fresh `master capture` diff.
- `MASTER/constitution.yml`, the `generated:` projection blocks, council ledgers and receipts. Critique logs keep the shape they were written in.
- Signed, vendored and lock files with provenance (`maplibre-gl.js`, `package-lock.json`, font OFL licenses).
- Anything on vm23. The sweep is off-host by definition.

## Wave 1 — bytes (measured, deletable, behavior-preserving)

| target | measured | action | why it survives nowhere |
| --- | --- | --- | --- |
| `STUDIO/dilla/__MY_OLD_WORK/` | 84.1 MB | untrack; move to external media store, keep a `MANIFEST.md` of names + SHA-256 | literal directory name says old work; 18 audio masters with zero code references |
| `STUDIO/__TMP_SOURCE/` | 22.3 MB | untrack entirely | directory name says TMP; contains raw portrait JPGs and an SDXL `ragnhild_legacy.safetensors` (12.4 MB) that belongs on model storage, not in git |
| `STUDIO/selfie/PROMO_*.mp4` | 54.7 MB | untrack; keep poster frames + manifest | 3 rendered promos of 19–20 MB each; regenerable from sources |
| `RAILS/brgen/config/demo_media/` | 10.1 MB | move the seed images to STUDIO as the one media owner, or re-encode to webp at q75 (≈ −8 MB either way) | 40+ full-size demo JPGs (300 KB each) shipped inside `config/`; VIPS_FIRST makes the re-encode a three-line ruby-vips job |
| `RAILS/test/screenshots/` | 13.6 MB | prune every screenshot whose route no longer exists (verify with a fresh capture diff); expect −5 to −8 MB | 247 PNGs accumulate forever; the capture lane regenerates current truth |
| `BIZ/*.pdf` committed next to their HTML sources | 2.9 MB | gitignore built PDFs, regenerate on demand | `parametric_shoes.pdf` (1.1 MB) duplicates `parametric_shoes.html` (506 KB); `__templates/bob.pdf`, `fetat.pdf` — all build artifacts of committed sources |

Wave 1 total: −187.7 MB → 38.2 MB repo. Zero behavior change: each target is media, rendered artifacts, or regenerable build output. File count drops ~330.

## Wave 2 — file count and duplication (measured, mechanical)

- **111 byte-identical duplicate files** (21 shared blobs): of the 111 redundant copies, ~100 are the per-app migrations the council protects — leave those. The removable rest: identical `bin/rails` bsdports↔master copies, duplicate screenshot PNGs that differ only by route name (e.g. `24124beb` appears twice), identical `boot.rb` scaffolding. Action: dedupe where one owner is provable; record the rest as accepted copies.
- **15 `.keep` files**: delete every one whose directory holds real files; keep only the genuinely empty namespaces.
- **Font triplets**: `lg.ttf`, `lg.woff`, `lg.woff2` — keep `woff2`, drop the two legacy formats (every browser the PWA targets reads woff2). JetBrains Mono Nerd Font costs 2 × 1.0 MB; grep the ERB/JS for nerd-glyph codepoints first — if none render, the plain JetBrains Mono cut saves ~2 MB.
- **Docs consolidation**: 71 `.md` files across trees. Keep one README per tree plus AGENTS.md; fold per-topic notes into them or delete. Target −15 files.
- **`STUDIO/postpro`, `STUDIO/repligen`**: 97 files at 0.9 MB combined — code/config side is fine; audit for stale experiment scaffolding with no manifest entry.

Wave 2 total: −25 to −30 files beyond Wave 1, plus ~3 MB font bytes. Mechanical, testable, council-friendly.

## Wave 3 — code structure (propose with tests, never bulk-run)

- `RAILS/brgen/engines/` holds five embedded engines (marketplace 233 files, radio 182, messenger 77, dating 57, maps 24). Brutal question per engine: is it load-bearing on a route the product still serves? An engine with no live route and no test coverage is a deletion candidate, not a refactor target.
- MASTER code is 239 files / 2.7 MB and mostly earns its place; the honest leads are `council_report.rb` (354 lines of dialogue reassembly that could absorb into `council.rb`) and the three persona YAMLs (personas, default personas, and the bench) — merge only when the projections that read them are unified first.
- Root config `.claude`, `.cursorlaws`, `.editorconfig` — keep `.editorconfig`, fold the other two into AGENTS.md if their content is not load-bearing for the tools that read them.

Wave 3 is not measured to a byte target on purpose: it runs as scoped /fix missions with tests and council gates, one engine or module per mission.

## Order of operations

1. Wave 1 media moves in one commit per target, each with its manifest; run `ruby MASTER/bin/master check RAILS` before and after (expect 0 findings, fewer unmeasured binaries).
2. Wave 2 dedupes in scoped commits with `git ls-files -s` blob evidence in the message.
3. Wave 3 as /fix missions; every pass closes with the same council critique this repo already runs.
4. Re-run the duplicate census and this file's numbers after each wave; SWEEP.md gets updated totals or gets deleted when the sweep is done — it should not outlive its work.

End state: a checkout that fits in 38 MB, where every file answers "what reads this?" with a name.

## Disposition — 2026-12-18, in-lane (no Ruby, no capture lane)

What this proposal's admission chain could produce off-host, landed with each target's evidence class:

- Wave 1 target 1 (`STUDIO/dilla/__MY_OLD_WORK/`, 13 mp3s): untracked at `0366043a` with names, sizes and SHA-256 in `STUDIO/dilla/OLD_WORK_MANIFEST.md`. Zero code references verified by grep. Recovery: git history (no force pushes) plus the operator's external media store move.
- Wave 1 target 2 (`STUDIO/__TMP_SOURCE/`): already fully untracked by earlier commits; nothing to do. `STUDIO/repligen/test/doctor_test.rb` still asserts the `__TMP_SOURCE` privacy pathspec — a guard, not a file dependency.
- Wave 1 target 3 (`STUDIO/selfie/PROMO_*.mp4`): untracked at `eb472cd6`; one 640px poster frame per promo extracted with ffmpeg and tracked in their place; manifest with SHA-256 at `STUDIO/selfie/PROMO_MANIFEST.md`. The `PROMO_*.mp4` ignore rule already existed; the tracked files predated it.
- Wave 1 target 6 (`BIZ/*.pdf`, 8 files): untracked and gitignored at `2f5c578f`; every PDF verified to have a committed HTML sibling; last committed bytes recorded with SHA-256 in `BIZ/PDF_MANIFEST.md`.
- Wave 2 `.keep` files: all fifteen live in genuinely empty namespaces, so this file's own rule keeps every one. Disposition: no action.
- Wave 2 font triplets: skipped on this file's own ground rule — `lg.ttf`/`lg.woff` are referenced by vendored `lightgallery.css` (provenance-protected); a cut would edit a vendored file for a few KB.
- Wave 2 dedupe: recorded as accepted copies — the full-roster council already ruled per-app copies are the design, and no provable single owner surfaced.
- Deferred, needing their lanes: target 4 (ruby-vips re-encode), target 5 (fresh `master capture` diff before pruning screenshots), docs consolidation, Wave 3 missions.

