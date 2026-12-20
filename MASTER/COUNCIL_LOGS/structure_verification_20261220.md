# Repository structure verification — 2026-12-20

Offline source inspection of cosmetic inventory items 007, 016–018, 027–029 at HEAD after the mechanical form sweep.

## Findings (no source change)

- **007 / 016–018**: No tracked `.bak`, `*~`, `.swp`, `.DS_Store` or similar recovery/backup files. Standard Rails `.keep` placeholders in `log/`, `storage/` and `db/*_migrate/` directories are intentional and retained.
- **027 / 028**: Every executable `.rb` under MASTER, RAILS and STUDIO carries a `#!/usr/bin/env ruby` shebang. Executable mode matches entrypoint use (tools, test runners, migrate scripts).
- **029**: Exactly two symlinks outside `.git`:
  - `.claude` → `STUDIO/repligen/agent-guidance/claude`
  - `RAILS/brgen/public/tunnel.html` → `../engines/playlist/public/tunnel.html`
  Both resolve and are deliberate.
- **009**: `RAILS/.pub5` is absent (retired in earlier work). Remaining `pub5` strings are compatibility markers in production-host detection, tests, or the native mobile app identifiers and stay.

## Evidence

- `find` over the tracked tree for backup/recovery patterns.
- `ls -l` and resolution check on the two symlinks.
- Shebang inspection on every executable Ruby file.
- `master check MASTER` PASS (0 findings, 252 measured files).

Items remain open only for residuals that later require a compatibility migration or off-host confirmation (e.g. 010 `pub5-alert` callers).

This receipt is advisory for the cosmetic inventory; the numbered items themselves are not marked complete until the full finishing phase records exact changes or justified non-changes at their natural owners.
