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

- `cd MASTER && rake test` — 76 runs, 523 assertions, 0 failures, 0 errors.
- `RAILS/test/browser_diagnostics_check_test.rb` — 20 runs, 134 assertions,
  0 failures.
- `RAILS/test/visual_contract_check_test.rb` — 12 runs, 84 assertions,
  0 failures, 1 skip (no live Chrome).
- `RAILS/test/visual_contract_blindness_test.rb` — 9 runs, 24 assertions,
  0 failures.
- `RAILS/test/visual_contract_lint_test.rb` — 6 runs, 20 assertions,
  0 failures.
- `RAILS/test/ad_visual_contract_test.rb` — 10 runs, 82 assertions,
  0 failures.
- `RAILS/test/rendered_invariants_check_test.rb` — 25 runs, 43 assertions,
  0 failures.

The browser-diagnostics test uses its fixture CDP. It proves the check's
capture, grading, manifest and pixel-evidence paths. It does not prove a live
Chrome session against every running Rails app; that matrix still needs the
apps, Chrome and the route manifest together.

## Remaining gaps

- The full pub5 `MASTER/web` Rails face was not copied; pub6 keeps its minimal
  `MASTER/web/index.html`. The pub5 face is a separate restoration decision.
- The pub5 `MASTER/test` suite and the full pub5 kernel (`lib/master.rb` and its
  loader) were not merged. The restored council and check code is present, but
  the pub6 `Agent` still uses its own council path.
- Live screenshot capture for every app, page and dialog still needs a running
  Rails fleet and Chrome. The restored route/surface data and check code are the
  foundation for that run.
- The restored pub5 code has not been brought to a zero-finding `check MASTER`
  state. Treat the test evidence above as the current proof, not a claim that
  the whole restored corpus is law-clean.
