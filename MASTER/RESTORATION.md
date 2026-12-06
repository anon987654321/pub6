# MASTER restoration and old-pub reassessment

This note records what was restored into pub6, what was deliberately left out,
and the evidence used. It is an orientation document, not a second law corpus.

## Sources

| Tree | Commit | MASTER files |
| --- | --- | ---: |
| pub5 | `beb242470c82327376a61d822cea1692443953d8` | 2970 |
| pub4 | `4cfe988a2c42bf16f34e99fda8f8611f889fe217` | 2595 |
| pub3 | `09663f79041452c48c5925998725d44719f59e67` | 440 total, no `MASTER/` |
| pub2 | `2ce661172b3c01dbcfb870188f4bda010859dba1` | 253 total, no `MASTER/` |
| pub | `ff73247ac8389c29dd6a9f426d16d39900c17815` | 4045 total, no `MASTER/` |

pub6's minimal kernel is retained. The pub5 `MASTER/lib/master.rb` and
`MASTER/lib/master/` implementation were not overwritten; only missing
support files were added.

The restoration and refit were rebased onto pub6 `main` at `c322eab` on
2026-12-06. Main's newer `Agent` council path, `design_tokens`/
`design_projections` split and `build_all_css` were kept; the restored checks
and web face sit beside them. `test_budget` now allows the optional support
Gemfile while still checking that the minimal kernel requires no gems.

## Restored from pub5

- `MASTER/checks/` — the rendered/browser check suite, route and surface data,
  fixtures and pixel baselines. This is what makes the RAILS screenshot and
  visual-contract tests able to run.
- `MASTER/tools/` — visual contract lint, ad audit, design tools and the
  operator-facing tool set that the checks call.
- `MASTER/data/` — tokens, council, personas, models, providers, law data and
  the rest of the data corpus.
- `MASTER/contracts/` — rails, openbsd, studio and master-client contracts.
- `MASTER/law/`, `MASTER/completions/`, `MASTER/man/`, `MASTER/plugins/`.
- The missing `MASTER/lib` support closure, including `lib/review/council/`,
  `lib/operator/`, `lib/visual/`, `lib/fix/`, `lib/ground/`, `lib/io/`,
  `lib/trace/` and the other files the checks and council load.
- `MASTER/Gemfile`, `MASTER/Gemfile.lock`, `MASTER/master.gemspec`,
  `MASTER/test_helper.rb`, `MASTER/convergence.yml`,
  `MASTER/PATH_OWNERSHIP.yml`, `MASTER/.rubocop.yml`, `MASTER/.reek.yml`.

## Restored from pub4

- `MASTER/docs/` — including `analysis/fix_slowness_audit.md`,
  `fix_coordinator_map.md`, `execution-contracts.md`, `free_compute.md`,
  `LOVDATA.md`, `mobile.md`, `synonyms.yml`, the visual notes and the
  history/recovery records.
- `MASTER/patches/ruby-4.0.9-statx-enosys.patch`.
- `MASTER/FACE_WORLD.md`.
- `MASTER/docs/legacy_plugins/` — pub4 plugin material kept as reference. It is
  not loaded as live plugins.

The pub4 `fix_slowness_audit.md` is the useful performance record: it explains
why the old loop paid 10–20 model calls per violation and why a pass could run
for hours. pub6's bounded loop addresses the same cost: chunks of eight files,
24 tool calls per chunk, a stop on a clean pass or an unchanged plateau, and a
single pass for product scopes that have no runtime-owned verification.

## Old-pub assessment

pub5 is the direct source for the restored MASTER support. pub4 is close to
pub5; its unique material is mostly older code plus the docs and patches above.
The pub4 checks, tools, lib, test and plugins are superseded by the newer pub5
copies. The pub4 `.ruby-version` pin, `.pub4` marker and old `bin` kernel
scripts were not copied.

pub3, pub2 and pub are earlier prototypes with different layouts:

- pub3 has `multimedia/dilla`, a 2024-era `rails` visualizer, `aight` chatbot
  prompts and `master.json`. pub6's `STUDIO/dilla`, `RAILS` and `MASTER`
  supersede the code. `aight/chatbots/prompts.json` and the visualizer layouts
  are candidates for prompt/UI archaeology, not live restorations.
- pub2 has the same `aight`, `dilla`, `rails` and `openbsd` prototypes plus
  `master.json.ANALYSIS.md` and `master.json.CHANGELOG.md`. Those two files are
  the useful historical record of prompt evolution; the code is superseded.
- pub is the original monorepo: `brgen_app`, old `plugins`/`modules`,
  `prompts-v37.json`, `autonomous.json`, `core.json` and the `__OLD_BACKUPS`
  archives. pub6's `RAILS/brgen`, `MASTER/plugins`, `MASTER/REFERENCE.yml` and
  `MASTER/constitution.yml` are the live successors. The old prompt JSON is a
  candidate for archaeology only.

## Evidence

- `cd MASTER && rake test` — 146 runs, 1624 assertions, 0 failures, 0 errors.
- `RAILS/test/browser_diagnostics_check_test.rb` — 20 runs, 127 assertions,
  0 failures.
- `RAILS/test/browser_diagnostics_live_test.rb` — 1 run, 7 assertions,
  0 failures with real Chromium; skipped on hosts without Chrome.
- `RAILS/test/visual_contract_check_test.rb` — 13 runs, 89 assertions,
  0 failures, 0 skips (chunky_png installed).
- `RAILS/test/visual_contract_blindness_test.rb` — 5 runs, 15 assertions,
  0 failures.
- `RAILS/test/visual_contract_lint_test.rb` — 6 runs, 20 assertions,
  0 failures.
- `RAILS/test/ad_visual_contract_test.rb` — 10 runs, 82 assertions,
  0 failures.
- `RAILS/test/rendered_invariants_check_test.rb` — 25 runs, 43 assertions,
  0 failures.
- `RAILS/test/checks/browser_flow_checks_test.rb` — 33 runs, 99 assertions,
  0 failures.
- `RAILS/test/checks/visual_capture_distinctness_test.rb` — 8 runs,
  14 assertions, 0 failures.
- `RAILS/test/checks/page_simulation_check_test.rb` — 15 runs, 54 assertions,
  0 failures.
- `RAILS/test/viewport_spill_check_test.rb` — 5 runs, 13 assertions,
  0 failures, 1 skip (no live Chrome).
- `RAILS/test/webgl_surfaces_check_test.rb` — 4 runs, 11 assertions,
  0 failures, 1 skip (no live Chrome).
- `RAILS/test/layout_stability_lint_test.rb` — 22 runs, 126 assertions,
  0 failures.

The browser-diagnostics test uses its fixture CDP. It proves the check's
capture, grading, manifest and pixel-evidence paths. It does not prove a live
Chrome session against every running Rails app; that matrix still needs the
apps, Chrome and the route manifest together.

## Live Chrome proof

With `/usr/bin/chromium` and `chunky_png` installed, `BrowserDiagnosticsCheck`
ran against a local HTTP page through the real CDP session: one route/viewport
cell PASS, a 19,544-byte PNG, and a manifest. The favicon 404 and console error
were retained as soft warnings, which is the intended grade. The direct
`CaptureEngine.still_screenshot` path also produced a valid PNG. This proves the
live capture, grading and evidence-delivery path. The proof is automated by
`RAILS/test/browser_diagnostics_live_test.rb`, which skips when Chrome is
absent. The Rails fleet itself still needs Ruby >= 3.4 and the app gems and
databases.

## Council validation

The restored pub5 council suite was run in a pub5 checkout with the refit
council files copied in:

- `test_council_crit_guard` — 5 runs, 6 assertions, 0 failures.
- `test_council_deadline` — 22 runs, 74 assertions, 0 failures after adding the
  OPENBSD and RAILS fixtures the suite reads.
- `test_council_deliberation` — 29 runs, 134 assertions, 0 failures.
- `test_council_personas` — 8 runs, 17 assertions, 0 failures.
- `test_council_tribunal` — 12 runs, 23 assertions, 0 failures.
- `test_council_visual_evidence` — 5 runs, 7 assertions, 0 failures.
- `test_council_voice_profiles` — 6 runs, 12 assertions, 0 failures.

`test_council_harvest` has six failures with `peer deliberation incomplete
(0/2)` in this environment. The pristine pub5 checkout shows the same failure,
so it is a local-model/test-fixture issue, not a refit regression. The pub6
`Agent` council tests pass as part of the 146/1624 suite.

## Remaining gaps

- The full pub5 `MASTER/web` Rails face is restored in this branch. The live
  Chrome proof uses a local HTTP page; the Rails fleet itself is blocked here
  by Ruby >= 3.4 and missing app gems and databases.
- The pub5 `MASTER/test` suite and the full pub5 kernel (`lib/master.rb` and its
  loader) were not merged. The restored council and check code is present, but
  the pub6 `Agent` still uses its own council path.
- Live screenshot capture for every app, page and dialog still needs a running
  Rails fleet and Chrome. The restored route/surface data and check code are the
  foundation for that run.
- The restored pub5 code has not been brought to a zero-finding `check MASTER`
  state. The minimal `long_file` detector is retired to match the restored pub5
  SmallFilesLaw, and `ruby_long_method` counts code lines rather than comments
  and blanks. Remaining findings are real long methods, mostly in the restored
  web and legacy reference code. Treat the test evidence above as the current
  proof, not a claim that the whole restored corpus is law-clean.
