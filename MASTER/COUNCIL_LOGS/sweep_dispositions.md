# Sweep dispositions — what the lanes landed

This is the disposition ledger of the root proposal `SWEEP.md`, moved here on 2026-12-18 when the operator withdrew that file. The text below is the ledger as it stood at `b51a725`; only its location changed. Each target names the commit that landed it, the manifest that records the bytes, and the lane still owed.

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

## What this ledger does not cover

Wave 1 target 4 (`RAILS/brgen/config/demo_media/`, 65 files, 10.1 MB) still ships full-size seed JPGs inside `config/`, and target 5 still needs the capture diff before any screenshot leaves. Both remain open. The critique at `sweep_critique_02203f7.md` adds two findings this ledger did not have: no gate ran on push until `a354683`, and the 247 screenshots have a reader in `MASTER/tools/rails/operator/capture.rb`, so a filename grep proves nothing about them.
