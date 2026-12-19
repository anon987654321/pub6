# Receipt-lane landing session — GLM, 2026-12-19 (second pass)

Session over `f8890a23` (off-host lane rebuilt from the checked-in recipe:
the sandbox host recycled mid-session twice, and `MASTER/tools/lane/bootstrap.sh`
carried the whole environment back — Ruby 3.4.13, bundled apps, extracted
libvips and zsh — in one command. That rebuild is itself the receipt the
checked-in tooling asked for.) Five landed boundaries, the first validated
all-apps census, and one discovered red fixed at the root rather than
registered. Every claim below carries its own receipt line.

## Landed boundaries (oldest first)

| commit | boundary |
| --- | --- |
| `122b7784` | brgen: the subscription webhook proven at the HTTP boundary (grant + dead-letter paths, 13 runs / 25 assertions) |
| `85eaf3fd` | bsdports: kind-first comment entry (F8) — Note/Port/Rapport/Kunngjøring, migration `20261219021000`, per-kind guidance (5 runs / 17 assertions) |
| `ae1bfe17` | RAILS/MASTER: env-check per app + shared checker; runbook test-context table; zsh joins the bootstrap debs |
| `b57e75db` | amber: the editorial seed survives the test that guards it (missing require, Reactable-vs-Likeable reaction surface, strict_loading, enum reader) — 1 run / 9 assertions |
| `edcfe4be` | RAILS: three census-runner bugs the first parallel run shook out (db-less master schema step, SimpleCov-broken receipt regex, String#last) |

## Census (first validated all-apps run, parallel — TEST_DB_ID is PID-scoped)

| app | receipt | verdict |
| --- | --- | --- |
| brgen | 2895 runs, 15129 assertions, 0 failures, 0 errors, 1 skips (1289s) | 0 unregistered reds, 0 stale rows |
| amber | 650 runs, 3361 assertions, 0 failures, 0 errors, 0 skips | clean after the seed fix |
| bsdports | 297 runs, 988 assertions, 0 failures, 0 errors, 0 skips | clean |
| master | 7 runs, 57 assertions, 0 failures, 0 errors, 0 skips | clean |

`RAILS/test/known_app_failures.yml` remains `{}`: the census's one discovered
red (the editorial seed) was repaired at the root, and the ledger's own
mechanism — unregistered red or stale row both fail the run — validated the
empty file end to end. Focused receipts behind the census:
`env_check.sh bsdports` ready, `contracts` ready with the documented ksh
skip, `brgen` 5/6 with the one actionable MISSING (the not-yet-built
stylesheet, exactly the truth the tool exists to name).

## Open (honest list)

1. F3, one composer instead of two (brgen) — a product decision as much as a
   refactor; the dialog-as-composer reading wants a rendered capture first.
2. F10, the sister-city trust surface — an owner decision, not a patch.
3. Nothing here is verified on real browsers or real hardware: the chromium
   lanes and system tests have never run on this lane (env-check names it).
4. Validation is episodic — the ledger holds only when a session hand-runs
   the census; nothing runs it on push.

## Third pass, same day: the full-fix restart

The host recycled again; the tree came back from GitHub alone, the lane
was rebuilt from the checked-in recipe (bootstrap.sh → bundle install ×4),
and the restart immediately paid for itself — three findings, each a real
defect the last session's receipts had no way to show:

1. `dc116eb2` (upstream, landed between sessions) extended coverage.rb to
   prepend into `SimpleCov::ViewCoverage::TemplateCompiler` — real in the
   bundles' simplecov 1.2.0, absent from the stand-in coverage_layout_test.rb
   writes. Every contract run since died at require time (147 files, 0 runs,
   147 red); nothing had run the suite since the commit landed. Fixed in the
   stub (`55147b23`): 147 files, 729 runs, 0 red.
2. Ruby 3.4's demoted default gems bite the lane twice: base64 (MASTER/lib
   requires it in four files; the contract runner is plain ruby with no
   bundle to own it) and minitest (the runner rejects results without its
   summaries). Both installed lane-side, and env_check contracts now names
   them as checks instead of leaving them to trial (`55147b23`).
3. The lane's bundled async-http-0.105.0 came up with files missing
   (connection.rb and three siblings absent; client.rb requires one at
   line 6), killing db:schema:load in all three suite apps. The gem on
   rubygems is intact — a scratch install has all six files — so the copy
   in the bundle corrupted during extraction; reinstall repaired it. No
   tree change; noted because a fresh lane whose gem extraction half-fails
   one install fails three apps with a truncated message worth knowing.

Census receipts (run_apps.rb per app, parallel, ledger `{}` validated):

| app | receipt |
| --- | --- |
| brgen | 2895 runs, 15129 assertions, 0 failures, 0 errors, 1 skips (1321s, red files: 0) |
| amber | 650 runs, 3370 assertions, 0 failures, 0 errors, 0 skips (210s, red files: 0) |
| bsdports | 297 runs, 988 assertions, 0 failures, 0 errors, 0 skips (90s, red files: 0) |
| master | 7 runs, 57 assertions, 0 failures, 0 errors, 0 skips (7s, red files: 0) |
| contracts | 147 file(s), 729 runs, 0 red |

amber's assertions moved 3361 → 3370 with the editorial-seed boundary in
the tree; every other receipt matches the second pass. The open list
above is unchanged.

