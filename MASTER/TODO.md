# Pub6 completion checklist (pub5 continuity)

Operator-authorized 2026-11-26. Inventory at `7ef6c1eef238`.

This is the human execution index, not a second task queue. Historical pub5
entries remain evidence of their own revisions, not verified pub6 completion.
Where an old registry no longer exists, use the current natural owner and
reconcile before removing the historical entry. An unchecked item
may be partially implemented, awaiting acceptance, or intentionally deferred.
Update its canonical owner with evidence before checking it here. Do not count
overlapping requirements twice. Never equate a source commit with runtime proof.

Work in dependency order; continue independent work past blockers. Preserve
existing behavior, laws, rights, credentials and operator-owned material.
Live vm23 deployment remains deferred until explicitly authorized. Horizon
items require the recorded pick/workstream and normal Law-gated admission.
Paid operations and external rights decisions retain their existing gates.

## Execution order

- [ ] Secure credentials and establish supported checkout/runtime.
- [ ] Finish MASTER autonomy, provider/Git resilience and recovery.
- [ ] Finish /fix candidate exploration, reciprocal council, synthesis and proof.
- [ ] Reconcile historical backlog and current registries.
- [ ] Complete authorized Rails features and refinements.
- [ ] Complete STUDIO and BIZ pipelines.
- [ ] Simplify source, configuration and documentation with evidence; keep five visible project roots, verify inherited paths, and complete editorial and rendered review.
- [ ] Run current-revision regression and acceptance suites.
- [ ] Deploy and verify vm23 when authorized.
- [ ] Run /fix across all five roots until measured convergence.

## /fix MASTER handoff (2026-12-07, HEAD 72bb4c6)

Status INCONCLUSIVE: gates green (321 runs, 0 failures; check 0 findings),
plateau not reached. Unread: `tools/design_tokens.rb`,
`tools/design_projections.rb`, `TODO.md` itself. Decisions and debts found:

- [ ] Operator decision: `ruby -c` counts as verification for a single
  agent turn's PASS (`Ledger#verification_command?`); /fix still requires the
  product suite for final PASS.
- [ ] Operator decision (PINNED_FETCH): local models are pulled by tag, not
  digest; `brew install ollama` is not version-pinned.
- [ ] /fix RAILS: decide whether `checks/support/brgen_vertical_surfaces.rb`
  (brgen surface data) belongs under RAILS.
- [ ] /fix OPENBSD: `rc.d/amber_jobs` and `vps_ci.sh` still export
  `PUB5_RAILS_ROOT=/home/dev/pub5/RAILS`; move them to pub6 paths, then drop
  the fallback in `tools/master_design.rb`. `OPENBSD/test/test_ci_mirror_contract.rb`
  lists `MASTER/tools/rails/operator/ci_guard.rb`, absent in pub6. Establish
  which MASTER paths the VPS vendors before folding the three identical
  stylesheet globs (DesignTokens, fallback and rhythm lints; 105 files each)
  into `EngineRoots`.

2026-12-07: BIZ subtree matches PR #47 path/blob for path/blob at `05a399f`; the PR is closed, not accepted as native rendered proof. The Rails workstation runner at `ad89510` replaces missing `ci_guard`, `dmesg` and `ci_step_cache` entrypoint dependencies without restoring production CI. The focused guard/runner test at `ba6688a` passed on isolated Ruby 3.3.8 (6 runs, 32 assertions, zero failures/errors/skips), with Git blob identity verified for the test, runner, process/log/production dependencies and four app entrypoints. Full app CI, legacy CI-mirror vendor paths, native OpenBSD and BIZ verifier replacement remain outstanding. Direct Rails/OpenBSD contract runners now refuse production and print complete failed-test output (`3a6bda0`, `7fd3fc2`); their full suites have not been executed.

2026-12-07: production marker policy and direct MASTER Rake refusal landed (`8df73ed`, `86bcf81`); focused guard tests 4 runs/12 assertions. Release plans now pin committed app, shared and mirror tree IDs and support `deploy openbsd --plan` (`c8096be`, `e4b895d`); fixture suite 7 runs/66 assertions. BIZ structural verifier restored (`c134e82`, `c1de705`); 6 runs/28 assertions plus actual pdfinfo acceptance/rejection of synthetic valid/corrupt PDFs. ACME dispatch now covers all 53 top-level declarations (`fdad7c2`, `7d54172`); isolated dispatch fixture 1 run/6 assertions, no native parser invoked. These focused Ruby 3.3.8 runs used matching source blobs; full current-revision suites, real BIZ PDF acceptance, native OpenBSD and release transfer/rollback remain open. No PR dispositions or production operations in this batch.

2026-12-07: native MASTER source staging and independent verification are exposed through `deploy master --stage DIRECTORY` and `deploy master --verify-stage DIRECTORY SHA`. Staging rechecks clean main at cached origin/main after writing; rejects linked, foreign-owned or writable release files/directories as applicable, seals the manifest, and syncs staged file bytes. The focused `OPENBSD/test/test_master_release.rb` suite passed on isolated Ruby 3.3.8 (11 runs, 105 assertions, zero failures/errors/skips) with exact Git blob parity for release code (`3cc9c074`), tests (`90d1c3bb`) and production guard (`a8983684`). Browser refusal tests added but not executed. Fresh remote revision, compatible runtime, artifact transfer, activation, rollback, and live health remain outstanding. No production or PR operations in this batch.

2026-12-08: MASTER's Rails/Falcon lock was committed at `462ca67`. Source staging now requires that committed lock (`ba4d208`), and no longer exempts MASTER from the fleet's locked Rails stack check. The exact release staging suite at `ba4d208` passed on isolated Ruby 3.3.8: 13 runs, 156 assertions, zero failures/errors/skips; tested blobs `1bbc02bb`, `04cbfd39`, `a8983684`. Fixture evidence only: no complete real-release rehearsal, native OpenBSD compatibility, legacy data migration or rollback proof.

2026-12-08: after the OPENBSD host-image cut (`f1ef860`), release planner/stager and tests moved to MASTER (`fd55c14`); integrity, PF, schema and domain checks and fixtures recovered at `54b4a86`. Exact-source isolated Ruby 3.3.8 verification: integrity verdict fixtures 5 runs/30 assertions, locale 1 run/12 assertions, zero failures/errors/skips. Tested blobs `acf92855`, `a8983684`, `65fb85d9`, `82b79efb`, `cef59099`. Full repository checks, moved release/PF suites, installer, legacy deployment references and native runtime evidence remain outstanding. No production work.

2026-12-08: release entrypoints now delegate to local planning (`25d1faf`); no production mutation authorized. Exact-source isolated Ruby 3.3.8 release staging and planner suites: 23 runs, 246 assertions, zero failures/errors/skips. Six verified blobs `77b6cee6`, `a8983684`, `6b16187c`, `2ab86f84`, `687f87fe`, `3f8f0172`. Shell entrypoints, full fleet, native startup and live deployment unverified. Recovered ingress source contracts remain pending execution.

## December proposal disposition

Review of PRs #30–34 and #40, 2026-12-06. Source integrations are not acceptance.
The PRs retain their original proposal text and history. This is the single
execution index; do not create proposal directories or a parallel admission
registry. Reconcile each item with the current owner and actual test evidence
before closing the corresponding PR. Numbers refer to sections of the PR.

#30 MASTER

1: receipt shapes now consumed by JSONL, checkpoint and intent owners (`fa71e11`, `dc81988`); 2: council ballots distinguish model declarations from runtime-observed diff and image inputs. Focused Ruby 3.3.8 harness: 6 runs, 36 assertions, zero failures/errors/skips, exact receipt/council/schema Git blobs. Full journal and perceptual integration suites, actual independent model execution and additional evidence-class producers remain unverified; 3: add read-only law-ID diff through the constitution owner; 4: existing source-blob/agent parity tests cover intent, verify; 5: capability-specific test outcomes, no duplicate file manifest or silently skipped tests; 6: distinguish quotes, paraphrases and thematic synthesis in existing law source records; 7: verify existing sandbox report and expose machine-readable deviations if absent.

#31 RAILS

1: extend inventory/stack contracts for active roots, statuses and ports; 2: audit direct HTTP callers through existing outbound boundary; 3: representative strict-loading regression per active app; 4: extend existing i18n checks with context, not a speculative new cop; 5: verify actual health response semantics, do not impose an invented shape; 6: prove worker artifact equivalence before deduplicating; 7: put verified app-specific operational facts in existing README/runbook owners; 8: verify horizon exclusion by actual discovery and admission, not marker alone.

#32 OPENBSD

1: compare plan/apply evidence and exact configuration identity in existing installer, no arbitrary TTL; 2: verify native relayd parser before activation; 3: read-only signing metadata report without keys; 4: verify generated inventory byte parity through existing generator/check; 5: extend ownership proof without adding a second privileged parser; 6: retain recovery receipts and hashes in existing deploy records, host clock is not a signature; 7: guard heavy work, not all legitimate host operations; 8: isolated restore rehearsal, no live DNS or vm23 mutation.

#33 STUDIO

1: reconcile existing provenance sidecars without rewriting historical receipts; 2: expose existing read-only action-specific consent validation; 3: catalogue pricing and spend receipts now own this, verify before adding anything; 4: existing vendor checks, add digest evidence only where missing; 5: audit atomic no-overwrite behavior, no marker bypass; 6: document and test actual provider failure/retry semantics; 7: private controlled candidate comparison with no invented quality scores; 8: verify soundtrack duration/hash/provenance through existing film/music integration.

#34 BIZ

1: machine-check evidence status in existing working sources, no competing register; 2: verify explicit Innovasjon Norge funding rows; 3: reconcile model amounts, units and periods with output; 4: consolidate actual release gates and retain independent visual review, no parallel status table; 5: appropriate legal scope disclaimer plus qualified review; 6: verify historical/current index labels; 7: existing aerospace research brief owns boundary, no new CONTRACT directory; 8: verify renderer/template parity by document class in existing build.

#40

Index duplicates this file and introduces an extra visible repository root. Reject the structure; retain proposal provenance here and in PR history.

- [ ] Complete the still-unproved parts of #30 in the existing MASTER runtime and tests.
- [ ] Complete the still-unproved parts of #31 in the existing RAILS inventory, shared code and contracts.
- [ ] Complete the still-unproved parts of #32 in the existing OPENBSD installer, checks and recovery path.
- [ ] Complete the still-unproved parts of #33 in the existing STUDIO consent, provenance, catalogue and render paths.
- [ ] Complete the still-unproved parts of #34 in the existing BIZ research, source, build and verification owners.
- [ ] Resolve #29 with truthful accessible media descriptions and rendered review; nonempty generated labels are not sufficient evidence.
- [ ] Review remaining legacy-restoration PRs #13–16 for unique capabilities not retained in current owners, without wholesale restoration.
- [ ] Reconcile all PR dispositions against exact current revisions and close only with truthful evidence; retain rejected diffs in GitHub history.

### Offline repair receipts, 2026-12-06

PRs #41–45 report scans at `e8f9dd690be84a58189603354804f6990771f3a4`.
Reported findings: MASTER 8, RAILS 1719, OPENBSD 117, STUDIO 307, BIZ 20
(total 2171). Each reports exit 2, no local model, no repair, no closing
verification or council. These are historical detector observations, not
confirmed violations or current-revision acceptance. PR #42 also preserves
an earlier 1718-finding Rails run at `99950e0`. Retain the logs in the PR
history rather than adding dated transcripts to the project trees.

- [ ] Reproduce on current main with a supported local model and toolchain;
  compare findings by rule, scope and revision. Review the 1039 reported
  Rails credential-pattern hits without exposing candidate secret values.
  Distinguish fixtures and false positives from actual credentials.
- [ ] Verify behavior after mechanical, semantic and perceptual repair;
  do not split coherent files or delete legitimate diagnostic output to
  improve a detector count.

PR #2: retire the unconditional 300-line file finding; retain method-body
length as a review signal, excluding blank and comment-only lines. Preserve
strict admitted-file write scope instead of granting recursive directory
creation authority. Existing historical fixtures remain as counterexamples.
Current-revision full-suite acceptance remains outstanding.

## Scientific invention and physical embodiment

Future operator brief, 2026-12-06: explore whether MASTER can support physical
embodiment, civil spacecraft and ocean research, additive fabrication and
non-chemical propulsion. This is research, not an approved vehicle, budget,
engineering baseline or autonomous actuator authority. BIZ owns the mission
research; use its existing aerospace additive-manufacturing brief. MASTER owns
reusable scientific method; STUDIO owns generic fabrication tools.

- [ ] Design a domain-neutral research workflow using existing provenance, council, receipts and verification: exact source, claim identity, scope, assumptions, uncertainty, contrary evidence, next discriminating test and revision history.
- [ ] Separate mathematical consistency, testable hypothesis, controlled observation, independent replication and qualified subsystem/mission acceptance. Preserve null and negative results; never elevate simulation, model votes or publication into experimental evidence.
- [ ] Investigate established non-chemical momentum exchange separately from speculative metric, vacuum and reactionless claims. Require conservation-law accounting, unresolved-physics disclosure and independent review; no asserted thrust, transmedium capability or flight readiness without evidence.
- [ ] Research benign physical embodiment, materials qualification, digital twins, process traceability and non-flight prototypes, with explicit interface, energy, environmental and safety constraints. Compare conventional manufacture with additive processes; no claim of complete self-replication.
- [ ] Develop literature/source verification and adversarial artifact review before proposing controlled research; record null hypotheses, uncertainty and plausible conventional explanations. Human experts retain experimental authorization and safety-critical control.
- [ ] Scope BIZ feasibility and business case by customer need, qualified partners, regulatory/safety review, costs, stop conditions and evidence gates. No hardware procurement, powered flight, deep-water operation or funding submission is authorized by this entry.

The original concept is a research direction. The first deliverable is a
traceable evidence review, not a propulsion blueprint or an operational craft.

## MASTER web continuity

The native face, preview and Rails ingress are independently opt-in. Preserve
the legacy production origin and service until their successors have evidence.
The inspected pub5 reference is `beb242470c82327376a61d822cea1692443953d8`;
its routes are in `MASTER/web/config/routes.rb` and customer schema in
`MASTER/web/db/schema.rb` at that revision. A source inventory is not a data
backup, proof of the running revision, or permission to perform paid actions.

Verified on a disposable Linux sandbox, revision `6893681d1c4fcef8278bedd74f253bc3c7902a27`, Ruby 3.3.8 and zsh 5.9: MASTER regression suite 184 tests, 4,106 assertions, zero failures/errors/skips; live WEBrick rehearsal passed asset identity, HTTP authorization, preview isolation and listener release. Earlier revision `64a2598b08c454f443bc02ebd25cfbdfe8e12ed5` additionally passed the Rails face contract (5 tests, 90 assertions) and browser speech unit tests (2 tests). The current constitutional scan measured 79 files and reported four remaining structural findings in the constitution test and Rails lint tools. These receipts do not establish real browser rendering, native OpenBSD, paid API migration or production cutover.

2026-12-07: revision `d39ef6d3cccc5a11b0e25ecbc3fcfe79ba83505a` passed 190 MASTER tests, 4,130 assertions, zero failures/errors/skips and the constitutional scan (79 measured, zero findings, 28 intentional fixtures). At `be3f29d6b2248a9fc3c6a04330c59659a4e45511` both Falcon 0.57.0/Rack and WEBrick 1.9.2 passed live loopback rehearsals after correcting bodyless Rack requests. At `6a6ecd1f7c3cdeecef20e380de6036e3dd8c8507` the Rails face contract, speech unit tests, all six chrome i18n baselines and CSS fallback drift passed. The subsequent changes did not alter those assets or lint tools. These are Linux observations, not native OpenBSD startup or actual browser rendering proof.

Browser evidence, 2026-12-07, revision `a4c7206969dfc976670eeb550e23f821564cc209`: Chromium Headless Shell 159.0.8154.6 with software WebGL rendered the canonical local HTML at 1280x800, 390x844 and 320x568. Each had one canvas, no horizontal overflow or JavaScript errors, and honored the reduced-motion preference. Forced WebGL context loss at desktop size switched to Canvas2D with one canvas. The mobile capture showed weak eye/mouth definition. Revision `5933ca100c5d95e66af75f0996bae376c0492ee4` refines projected negative space and stops the animation after settling when idle. The sandbox expired before the revised rendering could be verified. HTTPS embedding, terminal interaction in a real browser, visual acceptance and repeat verification remain open.

Browser acceptance, 2026-12-07: at `5b47460ccf617ce24b203b9f855ea4679f0c5d1f`, actual Chromium/WEBrick verified idle frame cessation, wrong token rejection, authenticated /help, morph during a delayed real HTTP request, return to rest, token-input clearing, WebGL context-loss recovery and preview controls. Three rendered mobile treatments were compared; `64cf748674a1e016b547b03dc135671360971e91` selects the more legible face with stronger sockets and larger points. The tested sandbox particle blob matches the published blob `0eee4f693d147adbb6cc0c3a906a111c5e65c7a0`. Local synthetic HTTPS origins verified approved sandboxed preview framing and CSP refusal of both unapproved framing and operator framing. The opt-in Chromium integration test at `2fc20eba8e29d8d4d74dbf573b7c8f09f1eea2cb` passed against the sandbox checkout with that particle blob and test file. Web regression 19 tests/152 assertions and Rails face contract 5 tests/92 assertions passed. Real public HTTPS, native startup and independent aesthetic acceptance remain unproved.

- [ ] Verify the native face on an independent HTTPS origin and real browser; leave legacy routing intact.
- [ ] Verify Rails preview and ingress independently, including credential separation, transcript isolation, full reply delivery and rollback of each configuration override.
- [ ] Preserve the paid API's existing `api_keys` and `api_copy_reviews` records, token digests, subscription identifiers, usage periods/counts, and receipt provenance. Compare against an authorized read-only snapshot before considering migration.
- [ ] Prove the existing API contracts for lint, copy review, key status/rotation, portal, checkout and authenticated Stripe webhooks on isolated fixtures. Test atomic quota accounting, replay, invalid signatures, revoked keys and failed operations without real charges.
- [ ] Preserve pairing issue/list/revoke and administrative authorization, persistent chat/session isolation and history, cancellation, dashboard, TTS and event streams; verify actual legacy owners and data before migrating them.
- [ ] Prove native OpenBSD startup, TLS routing, resource limits and restoration of the retained release before any production cutover. Do not run the rehearsal or heavy tests on vm23.

## Recent /fix and product requirements

2026-12-07: revision `66939975462e928400b224c5294aa89ebab4d3cd` passed 216 MASTER tests, 4,268 assertions, no failures/errors/skips, and zero findings across 84 measured files. Static perceptual review distinguishes explicit visible FAIL from absent evidence, binds reviews to owned input fingerprints, and feeds concrete visual rejection into another scoped repair pass. Scripted lifecycle tests prove revision and unchanged-rejection termination; they do not prove a live local model can produce a successful visual repair. Independent rendered candidate comparison and live model acceptance remained open at that revision.

2026-12-07: revision `44cd17e9bb0365f77a04421e711d6553929d5ef4` passed 222 MASTER tests, 4,487 assertions, zero failures/errors/skips and zero findings across 86 measured files. `visual_candidates` now renders 10–50 complete scoped alternatives plus unchanged control, compares actual screenshot pairs through three independent configured reviewers and reciprocal ballots, and permits the lead to recommend only a shortlisted candidate. Fixture tests exercise 22 distinct captures, 60 specialist votes and final selection without checkout writes. Live Chromium candidate rendering and actual local multimodel inference remain unverified; Rails-wide candidate admission remained outstanding at that revision.

2026-12-07: revision `0ef0044b74848725c0b802f6be24e176a603f607` passed 239 MASTER tests, 4,596 assertions, no failures/errors/skips, and zero findings across 86 measured files. Completed visual comparisons bind final acceptance to exact owned-source fingerprints; `apply_visual_candidate` applies the selected replacement bytes through the existing guarded write tools. Tests exercise selected and unselected final source, changed dependencies, abstention, stale control, superseded selections, and persisted receipt reload. This is fixture-backed lifecycle proof, not live multimodel artistic acceptance.

2026-12-07: actual Chromium candidate rehearsal at `519a1643a2dab6e2429d34f27d090d73001eaf99`, unprivileged Linux sandbox with deny-all outbound policy: 22 actual PNG captures across ten passive HTML alternatives and unchanged control, 60 scripted specialist ballots and one scripted editor, exact receipt-based application PASS. The original source was unchanged before selection. This establishes actual capture-to-application plumbing, not live model judgment. At `5f5d958001fbcc2bdab4e82244acecf969122e46`, model preparation and automatic opt-in /fix preflight passed the full MASTER suite (249 tests, 4,661 assertions, zero failures/errors/skips) and scan (89 measured, zero findings). Preparation tests use simulated inventory/pull responses; no actual model weights were downloaded. Ollama runtime provisioning, real local multimodel vision inference and hardware/context readiness remained open at that revision.

2026-12-07: revision `1e61ccf34af57c5d34754fb211497c88920eef0f` passed 267 MASTER tests, 4,763 assertions, zero failures/errors/skips, and zero findings across 94 measured files. Hardware planning, opt-in Homebrew installation path, scoped daemon supervision, installed-weight reuse and synthetic lead/tool and four-image probes are implemented. Real child-process lifecycle fixture verifies loopback/cloud/concurrency configuration and termination; 2 GiB sandbox refused the automatic model plan. Two structural findings and a port-stub fixture error were corrected and retested. No actual Homebrew installation, model weight download or live multimodel inference was performed in this iteration. Mac hardware/context fit, non-Homebrew runtime installation and complete autonomous visual repair remain unproved. Interrupted multi-file applications retain the existing per-file recovery evidence; they are not an atomic multi-file transaction.

### /fix transition supervision

2026-12-08: journaled owner verification now runs beneath an independent
process-group guardian with a parent-death pipe and inherited checkout lease.
The guardian reaps its direct child before releasing the lease on cancellation;
no stale PID from a journal is signalled. At `89fdf45`, isolated Linux Ruby
3.3.8 ran the exact committed `test_process_guard.rb` and process runner
blobs (`67520334208022b08bc0f4f73118161eb0817057`,
`65fb85d9d0d70fb37697a41541ba844fec4ef27b`): 6 runs, 26 assertions,
zero failures/errors/skips. Actual SIGKILL of the repair parent while its
child ignored TERM retained the lease until the direct child was reaped.
An initial normal-exit regression was fixed by reopening the guardian's
standard streams to the null device (`aaee2a2`). Native OpenBSD/Ruby 4,
full journal integration, escaped process groups, abrupt guardian death,
preflight/model-call supervision and adaptive deadlines remain unverified.
No vm23 or PR operations.


2026-12-08: journaled owner verification now records command start, ordered
base64 output chunks and terminal receipt, using the existing private ledger.
An unmatched start is terminalized as transition_missing on resume, without
claiming its child exited. The process runner streams on the owning thread,
retains original output bytes and bounds process-group termination and drain.
At `2d7c3e4`, the exact published process runner blob
`119ca2a4cb899e0c9c7eb15d0ae70356416af929` passed an isolated Ruby 3.3.8
harness (9 runs, 34 assertions, zero failures/errors/skips), including
binary output, timeout, sink failure, interrupt and inherited pipe handling.
Full journal integration, native Ruby 4/LibreSSL, external watchdog,
orphan-child identity/termination and adaptive phase deadlines remain open.
No PR or production operations.


2026-12-07: model preparation and selection now run under the repair lease, with a durable preflight phase (`a0d0d6e`). Failed preparation retains the admitted mission; consumer exceptions propagate to the journal (`813775c`). A Linux Ruby 3.3.8 isolated journal rehearsal used the exact committed journal blob `f247460186912099eeaa5089898dc62159843073` and a fixture ledger: 5 tests, 32 assertions, zero failures/errors/skips. CLI integration tests added but not executed; independent watchdog, streaming child receipts and full-revision acceptance remain open. No vm23 operations.

- [ ] Persist a run-scoped phase receipt before every blocking operation and terminalize incomplete phases on recovery.
- [ ] Require and verify durable handoffs from mission link to budget, plan, pass, proof and delivery; name a missing edge as `transition_missing`.
- [ ] Stream phase-owned child output and process exits into the existing event bus and run receipt.
- [ ] Show only run-scoped current progress in status; reject historical logs, stale heartbeats and PID-only claims.
- [x] Parse flagged `/fix` targets consistently in process status, mission routing and lifecycle receipts.
- [ ] Supervise blocking phases outside the repair process; on missed liveness, capture bounded diagnostics, terminate the process group, roll back and release the lease.
- [ ] Resume from the last completed phase, with its recorded recovery action, rather than from an opaque active run.
- [ ] Replace competing fixed pass/time displays with evidence-driven convergence, dynamic phase deadlines and one policy-owned outer safety boundary.
- [ ] Verify an end-to-end stalled preflight: the supervisor emits `transition_missing`, terminalizes the receipt, releases the mission lease and permits a clean resume.

- [ ] Verify materially distinct alternatives (at least subtraction, correction and reuse), rejection of superficial variants, reciprocal council challenge and evidence-driven synthesis in ordinary and /fix routes.
- [ ] Expand whole-composition redesign only where scope and proof permit.
- [ ] Measure convergence, budgets, candidate outcomes and learning.
- [ ] Run all candidate, transaction, rendering and regression tests.
- [ ] Finish minimal MASTER/web face, logo, mic/camera/battery, terminal and prompt.
- [ ] Remove obsolete chrome without losing essential controls or accessibility.
- [ ] Verify single volumetric particle renderer, sculptures, morphs, stillness, asset parity and context recovery.
- [ ] Verify RG-69 audio, sequencing, mobile install, analog texture and instrument emulation.
- [ ] Improve cinematography-specific critique within the existing council.
- [ ] Verify BIZ document-specific composition, print output and accessibility.
- [x] Reconcile obsolete ASCII/WebGL-off fallback acceptance wording (source contract only; browser proof remains open).

## Convergence workstreams

Historical owner: `MASTER/convergence.yml` (pub5). Reconcile against current
`MASTER/constitution.yml`, `MASTER/lib/master/` and their tests; do not claim
that the retired registry exists or mark historical work complete without proof.

### missing (1)

- [ ] `ops_alert_channel` — Heartbeat FAILs leave the box through one operator-owned relay with an allowlisted endpoint and a secret held outside the tree, instead of relying on the operator looking

### partial (31)

- [ ] `studio_provenance` — Media provenance through every generation stage
- [ ] `security_capability_graph` — Capability ownership and least-privilege graph
- [ ] `event_replay` — Canonical event vocabulary, provenance and replay
- [x] `task_scoped_prediction` — Keep event prediction streams separate across correlated tasks
- [x] `prediction_evaluation` — Compare contextual event prediction with a shared-stream baseline using walk-forward scoring
- [x] `self_model_calibration` — Measure capability outcomes and confidence calibration from explicit evidence
- [x] `cognition_measurement` — Report workspace activity and saved-state restoration completeness without consciousness claims
- [ ] `task_outcome_learning` — Per-target /fix outcome prediction from hashed terminal receipts, scored before learning
- [x] `cognition_learning_benchmark` — Prequential outcome benchmark with a no-learning ablation and a constant baseline
- [ ] `browser_proof` — Rendered geometry, accessibility and performance evidence
- [ ] `search_quality` — Search relevance, explanations and quality corpus
- [ ] `moderation_governance` — Moderation evidence, appeals and audit
- [ ] `installation` — One-command host-aware installation and truthful doctor output
- [ ] `structural_craft` — SEAMLESS_INTEGRATION: contextual review for all changes, cause correction, subtraction, owner-based repair scopes, advisory complexity signals and council challenge. Run current-revision tests and live model acceptance before checking.
- [ ] `unified_command_language` — One semantic command surface across CLI web voice and device
- [ ] `media_effects` — Ruby-native analog audio and image processing
- [ ] `outbound_http_transport` — Shared outbound HTTP transport pins DNS resolution, bounds response bytes and time, rejects private destinations and never follows redirects with inherited authority
- [x] `brgen_feed_ranking_deterministic` — Deterministic recency-plus-engagement feed ranking in the dating ranked_for shape
- [ ] `amber_similarity_right_sized` — Wears-well-with from typed attribute vectors by brute-force cosine at wardrobe scale
- [ ] `master_face_breath` — The live stipple field gathers over 5.2 seconds and retains one deterministic identity carrier
- [ ] `master_voice_browser_dsp` — The browser builds the declared character presets - ring-mod aeval shapes, WaveShaper acrusher bits, the asetrate idiom as one modulated-delay shifter
- [ ] `master_voice_cooler_default` — Doubler and the room ship on as the default voice; ionosphere, midnight and shortwave are one env var away
- [x] `master_fleet_panel` — The dashboard renders the fleet - sibling health, load and the resource_guard order
- [x] `dilla_corpus_measures` — Sourced J Dilla microtiming, non-four-bar form, Bach/Satie lineage and Donuts sample-source notes are surfaced in the Dilla voice brief without becoming generator settings; exact chord transcription remains a listening gate
- [x] `free_compute_design_of_record` — Provider and model configuration own the available routing and quota defaults; live provider reachability and commercial limits remain measurement-dependent
- [x] `inconclusive_aging` — An INCONCLUSIVE that outlives its operation's review window reopens as FAIL carrying the receipt that first dated it, so tri-state evidence cannot settle into permanent amber
- [x] `constitution_self_budget` — Physical size is an advisory measurement; strict historical audit is opt-in.
- [x] `documentation_completeness` — A public contract is paired with its exact reader-facing document, and the delivery gate requires both paths in the same commit
- [ ] `conversation_quality_replay` — Representative conversations are replayed for answer-first behavior, continuity and interruption quality
- [ ] `generated_asset_freshness` — Generated tokens, CSS, face runtime and agent-contract pointers agree with their existing source owners
- [x] `fix_interruption_restart` — Interruption, rollback, durable Mission resumption and orphan receipt recovery survive process restart
- [ ] `council_readiness_admission` — Candidate-level consensus protects high-risk repairs without gating deterministic work
- [ ] `law_reload_diagnosis` — Law reload records its reason, resolved root and changed paths before reload semantics are altered
- [ ] `external_git_root_boundary` — An authorised external Git root may be observed read-only without local effects crossing into it
- [ ] `cli_session_receipt_observability` — A redacted run-specific receipt exposes the event ledger result without prompt text, tool arguments or raw stdout
- [ ] `interaction_campaign_400` — Exact interaction and fault coverage for the 400-case campaign without mapping unrelated tests
- [ ] `biz_document_family_pipeline` — Distinct business plan, funding, legal, corporate and financial document profiles publish as coherent HTML/PDF pairs
- [ ] `historical_finding_reconciliation` — Remaining historical P01-P11 findings are reconciled against Git history and their live source/test owners
- [ ] `redundant_core_require_cleanup` — REDUNDANT_CORE_REQUIRE findings are reviewed and removed only through governed /fix with before/after proof
- [ ] `brgen_place_directory` — One city-scoped Places directory shared by Maps, Events, Marketplace and Takeaway, with stable public slugs
- [ ] `messenger_device_presence` — Suppress chat pushes only on the browser or phone that has the conversation open
- [ ] `master_pair_admin_surface` — Authenticated pairing issue, list, revoke and token-free lifecycle audit
- [ ] `commerce_ledger_first` — Append-only idempotent credits and entitlement ledger before any new payment path
- [ ] `brgen_cold_start_feed` — Give a reader with no follows an honest, city-popular Following feed

### evidence (20)

- [ ] `voice_local_first` — Local-first speech ladder and real microphone proof
- [ ] `face_semantic_motion` — Large 3D face semantic motion and real-browser/device proof
- [ ] `rails_product_completion` — Production marketplace/auth/media flows
- [ ] `openbsd_appliance` — vm23 deploy, restore, DNS, TLS and resource proof
- [ ] `dilla_music` — Musical quality, authenticity and listening decisions
- [ ] `recovery` — Off-host backup and clean-host restore
- [ ] `personal_companion` — Resident voice-first phone companion
- [ ] `master_current_revision_acceptance` — Focused MASTER source, law, CLI, media and recovery suites on one compatible Ruby revision
- [ ] `rails_current_revision_acceptance` — All RAILS application contracts, app CI lanes and shared checks on one current revision
- [ ] `rails_host_seo_indexability` — Canonical-host SEO and indexability across the public RAILS surfaces
- [ ] `rails_budgets_and_ratchets` — Fresh-build CSS, JavaScript, PWA and responsive budgets remain under their measured ceilings
- [ ] `master_cli_latency_and_input` — CLI boot, first token, completed reply, memory and input responsiveness are measured on supported hardware
- [ ] `rails_focused_feature_acceptance` — Focused billing, API, identity, Radio import, sharing, concurrency, account-merge and marketplace regressions
- [ ] `openbsd_runner_acceptance` — Updated full OpenBSD runner and native proof on the supported host
- [ ] `studio_current_revision_acceptance` — Full STUDIO check, Dilla and LoRA focused suites on the current supported runtime
- [ ] `law_baymard_acceptance` — Law parity and Baymard UX gates on the supported toolchain
- [ ] `whole_repository_fix` — One genuine four-report /fix over MASTER, RAILS, OPENBSD and STUDIO with BIZ document review
- [ ] `shared_checkout_concurrency` — Shared-checkout lock ownership, interruption cleanup and path-scoped commit remain safe with another writer
- [ ] `rendered_accessibility_acceptance` — Rendered geometry, accessibility tree, keyboard, VoiceOver/NVDA and human task evidence
- [ ] `rendered_design_threshold_calibration` — Design thresholds are calibrated on measured rendered surfaces rather than treated as universal constants

## Capability gaps

Historical owner: `MASTER/data/gaps.yml` (pub5), absent from pub6. Picked items are not automatically accepted.

- [ ] `brgen_ai_feed_ranking` (picked) — AI feed ranking
- [ ] `brgen_cold_start_feed` (open) — cold-start feed as follows union city popular
- [ ] `brgen_creator_monetization` (open) — creator monetization
- [ ] `brgen_activitypub_inbound` (open) — inbound ActivityPub storage
- [ ] `brgen_recurring_events` (open) — recurring events / ticketing beyond an external link
- [ ] `brgen_city_population_seeds` (open) — city population in seeds
- [ ] `brgen_art_ad_banner` (open) — minimal art-directed sponsored banner
- [ ] `messenger_webrtc_calls` (open) — messenger voice and video calls (WebRTC)
- [ ] `messenger_notify_suppression` (picked) — notification suppressed while its conversation is open
- [ ] `messenger_business_crm` (open) — business inbox and CRM on messenger
- [ ] `marketplace_ai_recs` (open) — AI recommendations
- [ ] `marketplace_coupons` (open) — coupons / referral credit / bundle pricing
- [ ] `marketplace_contact_relay` (open) — anonymised buyer-seller contact relay
- [ ] `marketplace_liquidity` (open) — liquidity signals (empty categories, unmet demand)
- [ ] `marketplace_paid_boosts` (open) — paid listing boosts and category/homepage placement
- [ ] `marketplace_seller_analytics` (open) — seller, listing and promotion analytics
- [ ] `dating_premium_boost` (open) — premium memberships / boost / super-like purchases
- [ ] `playlist_creator_donations` (open) — creator donations / ad-free tier
- [ ] `referral_reward_consumption` (open) — member-visible benefits for playlist_pro and dating_pro entitlements
- [ ] `takeaway_pro_surface` (open) — takeaway Pro (restaurant promotion, coupons, loyalty)
- [ ] `tv_live_stream_infra` (open) — live stream infrastructure
- [ ] `maps_poi_substrate` (picked) — places as the POI substrate every vertical can query
- [ ] `commerce_shared_domain` (open) — one shared Commerce/Ledger/Campaign/Entitlements domain consumed by the verticals
- [ ] `commerce_private_seller_verification` (open) — seller verification badge for a seller with no shop
- [ ] `commerce_local_ads` (open) — self-service local advertising (CPC/CPM/fixed, geo and time targeting)
- [ ] `amber_fashion_embeddings` (open) — fashion embeddings
- [ ] `amber_visual_similarity` (picked) — visual similarity search
- [ ] `amber_fitting_room` (open) — virtual fitting room
- [ ] `amber_mood_matcher` (open) — mood matcher
- [ ] `amber_event_outfit_planner` (open) — event outfit planner
- [ ] `amber_sustainable_resale` (open) — sustainable styles / resale
- [ ] `amber_weather_suggestions` (open) — weather-based suggestions
- [ ] `amber_outfit_whole_score` (open) — outfit scored as a whole (item scores minus clash); wears-well-with on items#show
- [ ] `amber_trends_designers` (open) — global trends / local designer highlights
- [ ] `amber_style_agents` (open) — style agents (MASTER integration)
- [ ] `bsdports_multi_parsers` (open) — FreeBSD/NetBSD ports parsers
- [ ] `bsdports_semantic_search` (open) — semantic package search
- [ ] `bsdports_knowledge_graph` (open) — infrastructure knowledge graph
- [ ] `bsdports_package_intel` (open) — OpenBSD package intelligence
- [ ] `bsdports_cli_sponsorship` (open) — optional pay-what-you-want support handoff
- [ ] `master_fleet_health` (picked) — dashboard sees only its own container - the three sibling apps sharing the 1GB box are invisible
- [ ] `master_face_soothing` (picked) — the face has no stillness of its own - flash-class canvas filters, hard chrome, zero breath; operator asks for visually appealing and soothing
- [ ] `master_voice_dsp_lanes` (picked) — the browser voice cannot build the declared character presets - aeval, acrusher and the asetrate/atempo idiom are server-only, so an enabled preset makes terminal and face two voices under one name again
- [ ] `master_voice_cooler` (picked) — every character preset is disabled and the room is dry - the default voice carries no DSP character at all; operator asks for way cooler via digital sound processing and FM modulation
- [ ] `dilla_corpus_depth` (picked) — Donuts sample credits are sourced and timing/form/lineage are recorded; note-by-note chord arrays still require listening
- [ ] `free_model_lanes` (picked) — the free lane rides one OpenRouter free slug behind a stale 200/day quota assumption; the 2026 free-compute landscape - Groq's 14.4K/day free tier with free Whisper STT, OVH's keyless 2 RPM, OpenRouter's 50/day default with the $10 unlock to 1,000, the July 2026 GitHub Models retirement - is recorded nowhere

## Active Rails refinements

Owner: [RAILS/refinements.yml](../RAILS/refinements.yml).

- [ ] `shared-010` — Retire the .button-small class in favour of $compact-contexts; markup is meant
- [ ] `shared-029` — Serve embed thumbnails from a first-party cache; loading them from the provider

## Product horizon (aspirational; reconcile overlapping or already implemented slices)

Owner: [RAILS/apps.horizon.yml](../RAILS/apps.horizon.yml).

- [ ] brgen/core: AI feed ranking
- [ ] brgen/core: cold-start feed as follows ∪ city popular, home and local tabs
- [ ] brgen/core: creator monetization
- [ ] brgen/core: inbound ActivityPub storage
- [ ] brgen/core: recurring events / ticketing beyond an external link
- [ ] brgen/core: messenger voice and video calls (WebRTC)
- [ ] brgen/core: city population in seeds
- [ ] brgen/core: messenger notification suppressed while its conversation is open
- [ ] brgen/core: messenger complete enough to take over from Facebook Messenger for the operator's circle: E2EE, delivered-versus-read receipts, multi-device sessions, voice and video calls
- [ ] brgen/subapp_takeaway: delivery-area validation and cart expiry
- [ ] brgen/subapp_takeaway: merge takeaway into marketplace: food becomes a marketplace vertical on the commerce rail
- [ ] brgen/subapp_tv: live stream infrastructure
- [ ] brgen/subapp_dating: premium memberships / boost / super-like purchases
- [ ] brgen/subapp_dating: two-sided ranked_for (looking_for both ways)
- [ ] brgen/subapp_marketplace: AI recommendations
- [ ] brgen/subapp_marketplace: coupons / referral credit / bundle pricing
- [ ] brgen/subapp_marketplace: anonymised buyer-seller contact relay
- [ ] brgen/subapp_marketplace: duplicate-listing detection
- [ ] brgen/subapp_marketplace: Amazon / Kaufland.de / bol.com-class infrastructure: shipping-rate and label integrations, multi-currency, dispute and chargeback mediation, catalogue-scale search and independent scaling for the heavy surfaces
- [ ] brgen/subapp_marketplace: design pass at catalogue scale: shelf, product page, buy box, checkout, tuned to the Amazon/bol class
- [ ] brgen/subapp_playlist: creator donations / ad-free tier
- [ ] brgen/subapp_playlist: SoundCloud + whyp.it-class creator surface: creator uploads, reposts, waveform comments, profiles that read as discographies
- [ ] brgen/monetization: shared Commerce, Ledger and Campaign domains
- [ ] brgen/monetization: seller verification badge for a seller with no shop
- [ ] brgen/monetization: paid listing boosts and category/homepage placement
- [ ] brgen/monetization: seller credits with a transparent ledger
- [ ] brgen/monetization: seller, listing and promotion analytics
- [ ] brgen/monetization: self-service local advertising (CPC/CPM/fixed, geo and time targeting)
- [ ] brgen/monetization: takeaway Pro (restaurant promotion, coupons, loyalty)
- [ ] brgen/monetization: business inbox and CRM on messenger
- [ ] brgen/monetization: payments abstraction (refunds, invoices, VAT, reconciliation)
- [ ] brgen/monetization: revenue dashboard (MRR, churn, conversion funnel)
- [ ] brgen/monetization: marketplace liquidity signals (empty categories, unmet demand)
- [ ] amber/wardrobe: fashion embeddings (pgvector)
- [ ] amber/wardrobe: visual similarity search
- [ ] amber/wardrobe: virtual fitting room
- [ ] amber/wardrobe: mood matcher
- [ ] amber/wardrobe: event outfit planner
- [ ] amber/wardrobe: sustainable styles / resale
- [ ] amber/wardrobe: weather-based suggestions
- [ ] amber/wardrobe: outfit scored as a whole (item scores minus clash); wears-well-with on items#show
- [ ] amber/wardrobe: global trends / local designer highlights
- [ ] amber/wardrobe: style agents (MASTER integration)
- [ ] bsdports/core: FreeBSD/NetBSD ports parsers
- [ ] bsdports/core: semantic package search (pgvector)
- [ ] bsdports/core: infrastructure knowledge graph
- [ ] bsdports/core: OpenBSD package intelligence

## Operator-dependent acceptance

Historical owner: `MASTER/data/operator_seams.yml` (pub5), absent from pub6.
These require the named external environment, evidence or decision, not silent implementation.

### MASTER

- [ ] `android_consent_ux` — device
- [ ] `android_termux_install` — device
- [ ] `selfie_route_live` — provider
- [ ] `browser_vision_end_to_end` — browser
- [ ] `face_in_a_real_browser` — browser
- [ ] `voice_by_ear` — ears
- [ ] `worktree_delivery_against_github` — credential
- [ ] `github_token_rotation` — credential
- [ ] `release_acceptance_on_an_idle_host` — idle-host
- [ ] `external_assessment_on_authorised_targets` — credential
- [ ] `nmap_licence_boundary` — rights
- [ ] `assessment_business_hypothesis` — material
- [ ] `runtime_wishlist_reconciliation` — material
- [ ] `account_wide_transcript_coverage` — material
- [ ] `claude_code_hook_session_acceptance` — console
- [ ] `remote_branch_aliases` — credential
- [ ] `assistant_calendar_or_mail_live` — credential
- [ ] `messaging_channel_choice` — rights
- [ ] `session_browser_post_policy` — rights
- [ ] `advice_quality_human_review` — ears
- [ ] `deepseek_findings_export` — material

### RAILS

- [ ] `brgen_first_screen_in_chrome` — browser
- [ ] `tenant_isolation_live` — browser
- [ ] `messenger_journey_in_a_browser` — browser
- [ ] `payments_in_provider_staging` — provider
- [ ] `pwa_on_real_devices` — device
- [ ] `city_registry_matches_dns_and_tls` — registrar
- [ ] `journeys_in_all_three_apps` — browser
- [ ] `amber_dashboard_geometry` — browser
- [ ] `human_accessibility_participant_review` — rights
- [ ] `maplibre_runtime_and_vendor_decision` — rights
- [ ] `rails_stale_capture_source_reconciliation` — browser
- [ ] `seo_canonical_host_browser_crawl` — browser
- [ ] `visual_identity_acceptance` — browser
- [ ] `radio_tunnel_rendered_review` — browser
- [ ] `radio_whyp_tracks_imported` — console
- [ ] `paid_plans_live` — credential
- [ ] `checkout_steps_design` — material
- [ ] `search_focus_shadow` — rights
- [ ] `oauth_callbacks_live` — credential
- [ ] `amber_outfits_on_the_real_catalogue` — material
- [ ] `bsdports_lifecycle_on_openbsd` — console

### OPENBSD

- [ ] `shell_init_credential_rotation` — credential
- [ ] `unregistered_domains` — registrar
- [ ] `watched_all_target_deploy` — console
- [ ] `deploy_failure_trap_window` — console
- [ ] `second_offhost_backup_and_key_recovery` — console
- [ ] `dnssec_ds_at_registrars` — registrar
- [ ] `monitoring_and_crontab_on_vm23` — console
- [ ] `two_consecutive_deploys` — console
- [ ] `syspatch_in_a_console_window` — console
- [ ] `full_check_after_deploy` — console
- [ ] `privilege_migration_on_vm23` — console
- [ ] `manual_pages_on_openbsd` — console
- [ ] `prompt_parity_on_a_live_openbsd_shell` — console
- [ ] `openbsd_native_suite` — console
- [ ] `outbound_http_host_egress` — console
- [ ] `csp_enforced_on_vm23` — console

### STUDIO

- [ ] `repository_visibility_and_history_containment` — rights
- [ ] `wenche_subject_consent` — rights
- [ ] `lora_source_refresh_and_paid_training` — provider
- [ ] `private_media_and_history` — rights
- [ ] `person_renders_and_duet_video` — material
- [ ] `dilla_by_ear` — ears
- [ ] `reference_workflow_with_a_real_link` — ears
- [ ] `lora_route_end_to_end` — provider
- [ ] `paid_media_cost_proof` — provider

### BIZ

- [ ] `biz_template_preserve_first` — material

## UX acceptance

Historical owner: `MASTER/data/law/ux_refinements.yml` (pub5), absent from pub6.

### input

- [ ] `UX001` — Immediate acknowledgement
- [ ] `UX002` — Preserve an unsent draft
- [ ] `UX003` — Intentional multiline entry
- [ ] `UX004` — Bracketed paste safety
- [ ] `UX005` — Stable input while streaming
- [ ] `UX006` — Duplicate-submit prevention
- [ ] `UX007` — Command history navigation
- [ ] `UX008` — Searchable history
- [ ] `UX009` — Filesystem path completion
- [ ] `UX010` — Command completion
- [ ] `UX011` — Visible interaction mode
- [ ] `UX012` — Empty-input guard
- [ ] `UX013` — Unicode editing safety
- [ ] `UX014` — Explicit end-of-input behavior
- [ ] `UX015` — Recovery after command exception

### terminal

- [ ] `UX016` — Active target indicator
- [ ] `UX017` — Model/provider indicator
- [ ] `UX018` — Idle versus waiting distinction
- [ ] `UX019` — Truthful busy state
- [ ] `UX020` — Cancellation affordance
- [ ] `UX021` — Degraded-capability state
- [ ] `UX022` — Stable visual baseline
- [ ] `UX023` — Bounded status text
- [ ] `UX024` — Narrow terminal layout
- [ ] `UX025` — Face never intercepts prompt authority
- [ ] `UX026` — Monochrome operability
- [ ] `UX027` — No decorative banners
- [ ] `UX028` — Repository context visibility
- [ ] `UX029` — Canonical prompt vocabulary
- [ ] `UX030` — REPL versus system shell distinction

### diagnostics

- [ ] `UX031` — Outcome-first diagnostics
- [ ] `UX032` — Standard status verbs
- [ ] `UX033` — Elapsed-time reporting
- [ ] `UX034` — Actionable failure recovery
- [ ] `UX035` — FAILED versus INCONCLUSIVE
- [ ] `UX036` — No duplicate summaries
- [ ] `UX037` — Stable event prefixes
- [ ] `UX038` — Output navigation
- [ ] `UX039` — Precise failure location
- [ ] `UX040` — Bounded diagnostic traces
- [ ] `UX041` — Meaningful exit codes
- [ ] `UX042` — Predictable piped output
- [ ] `UX043` — Secret redaction
- [ ] `UX044` — Run identifiers
- [ ] `UX045` — Intentional quiet mode

### command_help

- [ ] `UX046` — Registry-generated completions
- [ ] `UX047` — Canonical command spellings
- [ ] `UX048` — Helpful unknown-command suggestions
- [ ] `UX049` — Explicit read/write boundary
- [ ] `UX050` — Target preview before mutation
- [ ] `UX051` — Normalized flags
- [ ] `UX052` — Dry-run semantics
- [ ] `UX053` — Clear usage errors
- [ ] `UX054` — Argument completion
- [ ] `UX055` — Copyable paths
- [ ] `UX056` — Machine-readable output schema
- [ ] `UX057` — Stdout and stderr ownership
- [ ] `UX058` — Useful command listing
- [ ] `UX059` — Risk-aware confirmation
- [ ] `UX060` — Conservative natural-language routing

### browser_recovery

- [ ] `UX061` — Scroll follows only near bottom
- [ ] `UX062` — Draft survives disconnect
- [ ] `UX063` — Reconnect does not duplicate turns
- [ ] `UX064` — Explicit stream terminal state
- [ ] `UX065` — Mobile keyboard and safe area
- [ ] `UX066` — Honest stop semantics
- [ ] `UX067` — Visible keyboard focus
- [ ] `UX068` — Accessible icon labels
- [ ] `UX069` — Status without colour
- [ ] `UX070` — Reduced-motion behavior
- [ ] `UX071` — Forced-colors behavior
- [ ] `UX072` — 320px reflow
- [ ] `UX073` — Preserve conversation text shape
- [ ] `UX074` — Usable touch targets
- [ ] `UX075` — Recoverable browser errors

### visual_accessibility

- [ ] `UX076` — Consistent prompt baseline
- [ ] `UX077` — Predictable heading wrapping
- [ ] `UX078` — Long identifier handling
- [ ] `UX079` — Tabular numerals
- [ ] `UX080` — Muted text contrast
- [ ] `UX081` — Unclipped focus ring
- [ ] `UX082` — Remove repeated metadata
- [ ] `UX083` — Clear primary action hierarchy
- [ ] `UX084` — Useful empty states
- [ ] `UX085` — Aligned field labels
- [ ] `UX086` — Contextual validation errors
- [ ] `UX087` — Stable loading layout
- [ ] `UX088` — Bounded animation duration
- [ ] `UX089` — Screenshot comparison evidence
- [ ] `UX090` — Text zoom and font scaling

## Historical reconciliation and release

- [ ] Reconcile 169 unchecked historical TODO rows at e21213daff7a409aed3372ecd966aa9a0b573936 against current owners, supersession and proof.
- [ ] Recover DeepSeek handoff and reconcile migration/restoration reports.
- [ ] Inspect TODO/FIXME and unimplemented-method matches; distinguish tests, abstract interfaces and real debt.
- [ ] Reconcile stale contracts and source/asset ownership.
- [x] Recheck branch divergence before any approved orphan-branch cleanup.
- [ ] Review private media/history and rotate exposed credentials through authorized owners.
- [ ] [Issue #5](https://github.com/anon987654321/pub5/issues/5): brokered Chromium acceptance.
- [ ] [Issue #6](https://github.com/anon987654321/pub5/issues/6): end-to-end completion.

## Execution receipts

- 2026-12-08: keyless public compute restored: oxllm and freellmpool live loopback catalogues, OpenRouter's free router using the existing environment key and zero-price constraints, optional credit-backed Gemini and Replicate, and recoverable route cooldown. Local lead preparation is deferred when public compute is available, then invoked for project-aware conversation without forwarding repository context. At `ec7df97`, exact Git blobs for `public_compute.rb` (`d4623d28e8d8dd3b7d1a8d58bbcf8267324dc1c6`), `provider.rb` (`df656178dc536828f1f2d4e8d728b5e4e33acc12`) and `test_public_compute.rb` (`d0e920394766f7b60cfdf6e3843e89c047c7087c`) passed isolated Ruby 3.3.8 tests: 8 runs, 40 assertions, zero failures/errors/skips; fixture credentials and no live inference. Owner CLI authentication entrypoints exist for Claude, Codex, Grok and ZCode; automated authenticated inference, additional CLI lanes, real gateway/model readiness, full terminal regression and credit balance remain unverified. No production or paid API calls.

- 2026-12-07: live context preflight and indexed rehearsal at `44a1a50` on pinned Qwen3-4B-Instruct-2507 Q4_K_M / llama.cpp b12646, prior recorded hashes reverified, 4 vCPUs / 8 GB, outbound deny-all before inference. Full diagnostic request rejected before generation: 68,652 prompt + 256 reserved reply tokens > 24,576 context. Short diagnostic request admitted: 22 + 256 tokens, actual response OK. Indexed spine/index/evidence tokenization 16,621; actual `/fix` request admitted at 17,921 prompt + 2,048 reserved tokens. At 153 s elapsed only 4,096 prompt tokens processed, no repair receipts or writes. Deliberately interrupted at 164.17 s; actual live test 1 run, 6 assertions, 1 failure; journal interrupted pass 1 INCONCLUSIVE. CPU prefill remains prohibitive in this environment. `43b7a2f` corrects opt-in test to require observed behavioral repair and the specific indexed coverage reservation rather than unconditional PASS; suite 274/4821, tool gates 10/22, MASTER check and diff check PASS on tested `44a1a50` plus test patch, published blob verified. Concurrent unrelated documentation changes not rerun. No full indexed repair or coverage proof. Sandbox stopped; vm23 untouched.

- 2026-12-07: local Qwen3-4B repair rehearsal at `519a164`, constitution 1.3.14 (be84f6d12e8f). Pinned Q4_K_M weights (SHA-256 3605803b982cb64aead44f6c1b2ae36e3acdb41d8e46c8a94c6533bc4c67e597) and llama.cpp b12646 (SHA-256 4f430ba722c4d13954981fe845768ebb84a9b712bc6da0cca23f36b05ab77738) matched upstream digests. Disposable 4-vCPU, 8-GB Linux sandbox; Ruby 3.3.8; deny-all outbound policy before inference, loopback gateway. Actual tokenizer: full prompt 68,005 tokens, evidence guide 3,290, spine alone 9,894. Full CLI rehearsal (98,304 context, no context shift) deliberately interrupted at 160.69 s; 1 run, 6 assertions, 1 failure because status INCONCLUSIVE, no model tool receipt or write; journal recorded interrupted pass 1. Separate 4,096-context synthetic transport probe with a deliberately short nonconstitutional prompt: actual model emitted two read calls and an edit, corrected subtraction to addition; unchanged acceptance test changed from 1 failure to 1 pass. Model omitted final read and returned bare PASS; this proves local transport and scoped behavioral mutation, not full constitutional repair or convergence. Full local-model acceptance remains INCONCLUSIVE. Sandbox stopped, vm23 untouched. No production or external model request.

- 2026-11-26: source acceptance contract reconciled for the single 3D face.
- 2026-11-26: inspected shared-029; first-party thumbnail cache is already wired into the embed view. Leave acceptance open pending endpoint/cache and browser privacy tests.
- 2026-11-26: design candidate admission hardened against empty/ambiguous file names, focus-outline removal and invalid zero shadow values; focused tests authored, NOT_RUN.
- 2026-11-26: direct Git checkout retried in the Ruby 3.3.8 environment; DNS resolution of github.com failed. Connector delivery works. Continue independent source work without claiming runtime proof.

- 2026-11-26: shared-029 cache intake now checks image signatures against the declared MIME type, with mismatched and truncated-header cases. Isolated Ruby signature smoke test: 1 run, 10 assertions, 0 failures; full service and browser acceptance NOT_RUN.

- 2026-11-26: shared-010 Amber creator profile edit/show migrated from explicit size classes to semantic header/showcase contexts, keeping existing compact declarations. Source regression authored; browser and Rails tests NOT_RUN. Keep shared-010 open for remaining sites.

- 2026-11-26: shared-010 Amber declutter/index, declutter/review and items/show now size action buttons through semantic list and navigation contexts. Focused source regression authored; rendered proof NOT_RUN. Shared partials and Brgen remain open.

- 2026-11-26: shared-010 shared search, MASTER invite and password toggle no longer name button size; Amber, Brgen and BSDPorts stylesheet contexts updated. Amber legacy selectors removed. Source contracts authored; runtime and rendering NOT_RUN.

- 2026-11-26: shared-010 ten Brgen core views migrated (Nearby, Events, Posts, Stories, Communities and Wiki). Existing contexts reused or semantic containers named, with RSVP scoped to its forms and collection headers scoped to direct actions. Source contracts authored; rendered parity NOT_RUN.

- 2026-11-26: shared-010 migrated fourteen remaining Brgen core view files across Messenger, Stories, Communities, moderation, partner programmes, federation and account settings. Scoped compact styling to the actual action groups; engine views and rendered acceptance remain open. Source tests authored, NOT_RUN.

- 2026-11-26: shared-010 migrated thirteen Dating and TV templates, including Turbo replacement forms; mixed verification and report controls retain their distinct sizes. Source contracts authored; rendered parity NOT_RUN.

- 2026-11-26: concurrent commits migrated Playlist, Marketplace, Maps, Takeaway and sortable controls; inspected the remaining search hits against current source. Retired the shared legacy sizing rule and opt-in, updated token vocabulary and lint (including nested engines), and replaced the 75-file ceiling with a no-size-class source contract. Keep shared-010 open for rendered acceptance; tests NOT_RUN.

- 2026-11-26: /fix candidate identity now preserves exact diff lines, significant whitespace and end-of-file newline markers. Visual winner attribution no longer credits the initial author for an unrelated winning proposal; trial diagnostics distinguish qualification from commitment. Regression tests authored; full suite NOT_RUN. Direct checkout still blocked by DNS.

- 2026-11-26: council nested deadlines cannot extend an outer phase; subsecond model-call budgets stay bounded, synthesis uses remaining time, explicit veto precedes missing-quorum checks, and arbitration includes the bounded artifact and respects candidate-specific location formats. Regression tests authored; full suite NOT_RUN.

- 2026-11-27: /fix synthesized revisions require a separate explicit council selection, with time reserved for re-review. A veto or inconclusive re-review discards the revision without promoting it. Repair ranking restores findings/test evidence/diff-size priority; inconclusive visual comparisons fall back to measured gain. Focused regressions authored; full suite NOT_RUN.

Equipped the checkout with Ruby 3.3.8 and the pinned MASTER bundle on
2026-11-27. Budget and plan receipts survive a crash and a new process can
distinguish an interrupted phase from the last completed phase. The plan
phase now includes durable plan binding. Journal and restart suites passed
37 tests and 162 assertions. The stalled-preflight supervisor and end-to-end
transition checks remain open.

On 2026-11-27, the CLI retained `--read-only` alongside `--apply` and process
status used the dispatcher's target parser. The CLI argument and status suites
passed 39 tests and 138 assertions. GitHub compared all 29 non-main branch tips
with `main@2b78bcb`. None had unique commits.

On 2026-11-27, the browser voice chain gained the low and high shelf filters
declared in `data/voice.yml`. Ten voice-chain tests and the generated-runtime
contract passed. Chromium's `OfflineAudioContext` confirmed both frequency
responses. Listening acceptance remains open.

The local-only five-tree run stopped during the MASTER pre-repair suite when
the workspace restarted. The last progress line counted 4,607 tests, with
121 failures and 74 errors so far. The run left no terminal receipt.

The fast gate now reports a stale or missing Law index without writing it.
The regenerated index contains 566 entries. Five focused tests passed, and
the fast gate reported a current index while preserving its bytes.

Five-tree acceptance remains open.

2026-11-28: Phase start and finish now reject missing or inconsistent run/phase
handoffs as `transition_missing`; binding a first plan invalidates legacy
unbound convergence without dereferencing a missing prior plan. Focused
regressions authored; runtime NOT_RUN. The local checkout cannot resolve
GitHub; the previous sandbox expired without a recoverable snapshot. Keep
transition supervision and end-to-end acceptance open.

2026-11-28: Assessment setup, convergence initialization, dependency analysis,
architecture exploration, research, conversation probing, instrument check,
reachability and transaction recovery now have run-scoped phase receipts.
Source wiring regression authored; runtime NOT_RUN. The command baseline,
pre-journal corpus and external stall supervisor remain open.

2026-11-28: Proof baseline reuse is scoped to the full target and rejects
rewound or unrelated Git history; final proof refuses missing units and newly
unmeasured checks even when known failures are unchanged. Four focused
regressions authored; full runtime NOT_RUN. Persistent Vercel sandbox resume
returned HTTP 402 (Hobby quota resets December 1 UTC); no billing changes made.

2026-11-28: Mission creation/link is now covered by a durable phase receipt
on both fresh and resumed run segments, with missing mission/attempt IDs
rejected as transition_missing. Updated lifecycle fixtures for the existing
phase API and added a mission-identity regression. Runtime NOT_RUN; full
external stall supervisor and acceptance remain open.

2026-11-28: Pass start/finish rejects missing runs, missing transaction IDs,
unknown passes and duplicate completion; pending Git delivery can still
advance to committed. Added a regression and corrected mission-link test to
assert the persisted JSON ledger instead of its in-memory payload. Runtime
NOT_RUN; end-to-end transition supervision remains open.

2026-12-01: Plan binding and convergence checkpoints now reject missing or
non-active run receipts as `transition_missing` before mutation or publication
of a plan-bound event. Regression covers missing and crashed runs, unchanged
journal state and positive/negative event publication. Source and regression
commits `30b4070`, `02cae72`, `e534134` read back from main. Runtime NOT_RUN:
local Git DNS fails, old Vercel snapshot is missing, and new sandbox creation
returns HTTP 402 for snapshot-storage quota. No billing, credentials or vm23
changes. Keep transition supervision and acceptance open.

2026-12-01: Plan refresh no longer converts a failed capture or journal
binding into an unchanged-plan result; the replacement plan is installed
only after durable binding. Standalone visual work, incremental full-scope
proof and reflection/wishlist continuation now have phase receipts. Full-scope
proof refuses a missing current run rather than using the stale caller copy.
Regression and wiring tests added (`8d7c4e3`, `df4c271`, `f1a7b0`, `787fae6`).
Runtime NOT_RUN: Ruby 3.3.8 is available locally, but the checkout remains
unavailable through DNS. Transition supervision and acceptance stay open.

2026-12-01: External StallWatch now disregards superseded stall reports and
honors the advisory cancellation boundary; machine heartbeats alone do not
clear an active stall. Ten isolated Ruby parser cases passed on Ruby 3.3.8
(transcribed methods, not the checkout suite). Repeated internal watchdog
failure now invokes the existing forced rollback/abort path rather than
merely stopping the watchdog. Regression tests authored. Commits `b6c3969`,
`0a1d117`, `5fefc9c`, `89a2a00`. Full runtime NOT_RUN; external preflight
supervision, durable recovery and lease-release acceptance remain open.

2026-12-01: Status distinguishes a pre-journal process (`pending_receipt`)
from durable active runs; queued trees no longer create synthetic active
rows. Current pulse requires matching run ID, target, host and timestamps;
pre-journal pulses additionally require a compatible process start and no
prior run binding. Journal phase starts and finishes publish run-scoped
heartbeat identity. Added stale/reused PID, prior-run and queue regressions.
Isolated Ruby 3.3.8 heartbeat identity smoke: 1 run, 10 assertions, 0 failures
(transcribed matching methods, not the repository suite). Source commits
`f83d5d1`, `6825305`, `d32b46e`, `fc1f593`, `44d5705`, `2e0ea67`,
`317572c`, `64618df`. Full runtime NOT_RUN; external preflight termination,
lease release and integrated acceptance remain open.

2026-12-01: `fix-here` now supervises advancing child-specific heartbeat
receipts in its own wait loop, without a separate thread racing child reap.
Missing startup receipts on write-authorized runs produce `transition_missing`;
stalled heartbeats trigger owned process-group TERM/CONT and KILL escalation.
Read-only modes without a run budget remain exempt until a valid pulse exists.
Invalid timeout settings fall back to the existing positive default. Isolated
Ruby 3.3.8 smoke (transcribed Heartbeat and limit methods): 3 tests, 11
assertions, 0 failures or errors. Repository and real-child fixture tests
NOT_RUN: GitHub DNS still fails in the local container. Source/test commits
`366f3f1`, `7150eb8`, `0bb1f55`, `2f815b2`, `ff9b336`, `0e39d6f` read back.
This detects lost heartbeat, not a stuck phase whose heartbeat still advances;
automatic durable terminalization, rollback, lease release and integrated
recovery remain open. No TODO checkbox closed on partial evidence.

2026-12-01: Mission, Supervisor, Heartbeat and TaskSteward now share one
lease-reclaimability rule. A confirmed dead local PID is reclaimable before
its recorded deadline; unexpired remote and malformed owner identities stay
protected. Claims and block-if-unleased decisions still recheck under the
mission lock. Regression authored for immediate same-mission resumption.
Isolated Ruby 3.3.8 smoke using the transcribed predicate and an actual reaped
child: 1 run, 10 assertions, 0 failures/errors. Commits `f2a392f`, `c04e778`,
`03ae969`, `53cc0d1`, `7ec0b54` read back. Full repository suite NOT_RUN.
This enables earlier reclamation by an existing scheduler; it does not itself
clear a dead child's lease at wrapper exit or prove transaction rollback.
External terminal reconciliation and integrated recovery acceptance remain open.

2026-12-01: Bounded recovery sweep: interrupted delivery respects --no-publish;
fresh invocations retain pending-pass identity; unresolved stranded transactions
stop new repair before corpus collection, with matching delivery left for its
journal-owned recovery. Missing delivery manifests fail closed, and committed
recovery manifests are retained until the journal acknowledges the commit.
Latest per-pass receipts supersede earlier attempts; delivery_failed no longer
counts as completed. Regression fixtures added for these boundaries, including
corrupt stranded state and retained transaction manifests. Source/test commits
`e8f52dc`, `6848832`, `b4ce499`, `ae4a020`, `0a36754`, `9791f61`, `b7274ba`,
`75167a8`, `a39f2bb`, `0619824`, `cf68738`, `3f3ad04`, `8a4a63f`, `ba9f832`,
`22f9404`, `7b5397b`; current versions of all 11 affected files read back.
Isolated Ruby 3.3.8 pass-projection smoke (transcribed methods): 3 tests,
9 assertions, zero failures/errors. `git ls-remote` still fails DNS resolution;
full repository and process-boundary fixtures NOT_RUN. External terminal
reconciliation, immediate abandoned-lease release, normal-pass commit/receipt
crash-window acceptance and product TODOs remain open. No unchecked item was
closed on partial evidence; no production operation or external model call.

2026-12-01: Write-authorized `fix-here` now invokes canonical coordinator
reconciliation after reaping its child. Exit reconciliation takes the existing
execution flock nonblocking, deferring to a new owner if held. Mission release
rechecks host, exact PID, target, attempt start and dead-process status under
the mission lock, retains checkpoint/goal, and clears lease into waiting with
the existing retry-base delay. An abandoned mission cannot produce a successful
wrapper exit merely because the child exited zero. Legacy same-process
coordinator receipts without a token remain ambiguous, not terminalized.
Source/test commits `33d1d80`, `339908f`, `f57d004`, `8356b5b`, `b10db4c`,
`0a0997a`, `864d859`, `df8064a`, `d43be57`, `d8a5680`, `8627c25` read back
across five files. Local Ruby 3.3.8 isolated smoke of transcribed lease-release
method with stubbed store and real reaped child: 2 tests, 16 assertions,
zero failures/errors; independent flock contention/release probe passed.
Integrated repository tests NOT_RUN (`git ls-remote`: DNS resolution failed).
Journal run resumption and transaction rollback remain the next owner's
responsibility; exit reconciliation does not claim either completed. No TODO
checkbox closed without full acceptance; no production or external model work.

2026-12-02: External phase deadline is independent of heartbeat freshness;
`MASTER_FIX_PHASE_MAX_S` defaults to 5400 seconds (90 minutes), a deliberately
conservative cap above the previously observed 56-minute RAILS preflight.
Repeated receipts for the same phase cannot extend it; corpus collection and
individual repair passes now have explicit phase labels. Deadline exhaustion
is reported as a timeout, not proof of inactivity. Forced abort reaches the
killer even when reporting, rollback or unproven-write cleanup raises;
watchdog failure is infrastructure, not timeout. Invalid wrapper termination
grace is rejected before rendered checks or child spawn. Source/test commits
`85dbe2a`, `3a184e5`, `73a90f7`, `455ce44`, `044aed8`, `3070dfd`, `a47be50`,
`5d09cd7`, `abecc6a`; eight affected source/test files read back.
Local Ruby 3.3.8 isolated transcribed Heartbeat/abort smoke with temp JSON
receipts and stubbed rollback/killer: 3 tests, 16 assertions, zero failures,
zero errors. Actual repository regression suite NOT_RUN: git ls-remote
confirmed DNS resolution failure. Phase deadline currently applies in the
external fix-here supervisor, not every direct invocation; command-wide wall
budget remains in RunBudget. Real process termination, startup latency,
integrated recovery and product acceptance remain outstanding. No TODO
checkbox closed on partial evidence. No production or external model work.

2026-12-02: Startup/proof reuse sweep: registry polish projection now parses
its YAML once and indexes critiques, preserving first-match semantics. Baseline
untracked enumeration uses Git pathspecs for the same proof inputs. Baseline
measurement rechecks its fingerprint before caching; inconclusive status is
not cached even without skipped rows. RAILS reading reuse requires a completed
status and an unchanged post-measurement fingerprint. Regression fixtures
added for these cases. Commits `75fff2d`, `2f339c9`, `b2c4d79`, `4cad4bc`,
`bb387a3`, `eedea76`; four modified files read back. Local Ruby 3.3.8 smoke:
transcribed projection with 200 candidates and a real Git pathspec fixture,
2 tests, 9 assertions, zero failures/errors. Full checkout and repository
regressions NOT_RUN (git ls-remote DNS failure confirmed). End-to-end boot and
baseline latency not measured; additional fingerprint checks trade a bounded
amount of work for correct cache admission. No TODO checkbox closed on partial
evidence, no production operation or external model call.

2026-12-02: Council evidence sweep: candidate exploration stops before
unreachable comparison rounds when the distinct-candidate quota remains
underfilled; expired PassClock prevents starting another round. Contradictory
KEEP/REJECT responses from a single specialist do not count toward candidate
comparison coverage. Structured judge picks use their location field rather
than references in the claim or repair prose; exact repository-relative
anchors are required, with BIZ and colon-line locations included in grouping.
Regression fixtures added for budget, comparison and repair anchors. Commits
`bbb2b82`, `2254362`, `4b325ab`, `31d7db5`, `c200dba`, `6873560`, `c621f65`,
`4b71866` read back across six files. Isolated Ruby 3.3.8 smoke of transcribed
coverage, grouping and file-anchor methods: 3 tests, 16 assertions, zero
failures/errors. Full suite NOT_RUN: GitHub DNS resolution failed. Actual
model-backed deliberation, semantic coverage, measured candidate quality and
visual implementation acceptance remain open. No TODO checkbox closed on
partial evidence; no external model request or production operation.

2026-12-02: Semantic verdict sweep: adversarial and comment-drift detectors
now reject empty/malformed/mixed replies, unknown pair indices, out-of-source
line anchors, and unavailable model capability as INCONCLUSIVE instead of
false clean readings. Canonical semantic streams validate actual source line
bounds before caching; expected non-results avoid repeated fault logs.
Comment-drift model calls withhold tools. Semantic cache keys are versioned
SHA-256 digests, disk reads stream lines and appends use a file lock with
private permissions for newly created files. Existing old-format entries
remain on disk but cannot match the new keys. Regression fixtures updated
and added in four test files. Commits `9eca9c3`, `9714e49`, `2db9792`, `6a635e2`,
`80af5fc`, `cbbaefd`, `5f56288`, `b6e7888`; all five affected files read back.
Local Ruby 3.3.8 isolated transcribed parser smoke with stubbed finding builder:
3 tests, 26 assertions, zero failures/errors. Full repository suite NOT_RUN:
`git ls-remote` failed DNS resolution. Real model assessment, whole-file
comment coverage beyond the existing bounded sample, and end-to-end cache
performance remain unverified. No TODO checkbox closed on partial evidence;
no external model calls or production operations.

2026-12-02: Repair source-custody sweep: scanner and repair now share an
exact SHA-256 source-byte fingerprint rather than structural counts. Apply
rechecks source after baseline verification and before accepting the repair.
Exception recovery and rejection restore only bytes matching the attempted
write; pre-write refusals no longer rewrite source. Matching-key finding-cache
entries with invalid payload shapes are misses. Regression coverage added in
three test files. Commits `0931232`, `9770f2b`, `2ea4484`, `457f06c`, `9b4161d`,
`6556179`, `e079e61`, `19dd4a0`; all six affected files read back. Local Ruby
3.3.8 isolated smoke of transcribed fingerprint and source-custody logic:
3 tests, 16 assertions, zero failures/errors. Repository suite NOT_RUN:
GitHub DNS resolution failed. Byte comparisons narrow the overwrite window
but do not provide filesystem-level compare-and-swap against concurrent
writers. Cache regression fixture not executed. No TODO checkbox closed on
partial evidence; no production operation or external model call.

2026-12-02: Semantic corroboration uses explicit `scan_fresh` with a
fiber-scoped flag restored on exit. Fresh confirmation bypasses file-level
semantic finding replay, detector in-memory and disk verdict caches, and the
model response cache, without overwriting prior semantic verdicts. It requires
an active semantic detector, respects scan policy and budget, and refuses
existing/new semantic gaps and lock timeouts. Dispatcher restricts fresh source
confirmation to local lanes. This measures repeated responses, not necessarily
independent model identities. Source/test commits `aea2fa1`, `3f9e150`,
`49896cd`, `dce38c0`, `b674b50`, `947d7ef`, `cc98d7d`, `96cf192`, `a136bc0`;
six affected files read back. Local Ruby 3.3.8 isolated smoke (transcribed
fiber-scope and stub cache routing): 2 tests, 11 assertions, zero failures/errors.
Full repository suite NOT_RUN: git ls-remote confirmed DNS resolution failure.
Real provider responses, independent model selection, and integration of all
cache and scan layers remain unverified. No TODO checkbox closed on partial
evidence, no external model request or production operation.

2026-12-02: Fresh semantic confirmation now selects a usable discovered
local model directly, bypassing the ordinary remote routing/fallback chain.
Loose semantic regression comparison excludes opportunity-tagged findings;
confirmation requires a matching source line, warning-or-higher severity,
and sufficient repeated occurrences, rather than an unbounded membership hit.
Source/test commits `3a24fbd`, `8df8f5a`, `f4e54f8`, `c28b510` read back
across four files. Local Ruby 3.3.8 isolated smoke of transcribed selection
and corroboration methods with stubbed lane health: 3 tests, 15 assertions,
zero failures/errors. Full repository regressions NOT_RUN: git ls-remote
confirmed DNS resolution failure. Model provenance across cached initial
findings and distinct model identity remain unverified; no independent-model
claim. No TODO closed on partial evidence; no external model calls or vm23
operations.

2026-12-02: Cross-file review: method signature comparison includes lexical
owners; caller hints query the target Git checkout, distinguish no matches
from failures, and match punctuation literally. Reflexion refuses incomplete
or over-budget diffs rather than approving truncated evidence. Commits
`7b6c9be`, `a6fbed7` read back. Local Ruby 3.3.8 isolated transcribed methods
with real temporary Git repositories and diffs, stubbed Exec wrapper:
4 tests, 15 assertions, zero failures/errors. Full suite NOT_RUN (GitHub DNS
resolution failed); caller graph remains lexical and bounded, not complete.
No TODO checkbox closed without canonical acceptance evidence.

2026-12-02: Brgen feed boundary sweep: infinite-scroll post pages now use
the same blocked-author exclusion as the initial page. Regression fixtures
cover pagination blocks and cold-start exclusion of blocked authors, removed
posts, private communities and posts from another city. Source/test commits
`3651adf`, `4389b58`, `5ad9ee9`, `98116d2`; convergence evidence updated
in `9ac0c7e`. Repository suite NOT_RUN: local GitHub DNS resolution fails,
Rails gems are absent, and the existing Vercel sandbox is stopped without
persistence. No TODO checkbox closed without acceptance. No vm23 operation
or external model request.

2026-12-02: Brgen pagination parity: home and posts reflexes now call the
same Shared::LiveSearch filter as their first pages, without duplicating
search analytics. Appended rows target the actual feed lists, independently
of sentinel state; posts rows are wrapped in li. Radio slots survive scroll
and direct page navigation, and no-JS pager fallbacks are restored. The
shared insertion default is unchanged for other reflexes. Focused regression
fixtures authored. Source/test commits `e0b4a7c`, `3a712bd`, `21abe1e`,
`c278e74`, `5845d58`, `5ae8fe4`, `6526e66`, `8930a1a`, `a718452`,
`ba4f7b6` read back; canonical search evidence updated in `610104f`.
Local Ruby 3.3.8 isolated transcribed insertion-target smoke: 1 test,
7 assertions, zero failures/errors. Repository and browser suites NOT_RUN:
GitHub DNS resolution fails and local Rails dependencies are absent.
Other feed surfaces, offline card parity, actual browser insertion and
full search quality remain unverified. No TODO closed on partial evidence,
no production operation or external model call.

2026-12-02: Shared thumbnail/privacy and transport sweep: the total outbound
HTTP deadline now includes DNS resolution, and its DeadlineExceeded escapes
the resolver's ordinary timeout rescue. Cache lookups refuse symlinks,
oversized files and invalid image signatures; existing missing/corrupt
thumbnail records become due for the bounded refresh job after one day,
without provider contact on normal page views. Regression fixtures authored
and outbound contract documented. Commits `9ae39c4`, `944bb90`, `2b448b4`,
`ad59e06`, `cc06bd4`, `b7e40cf`, `57bf0ec`; seven affected files read
back. Local Ruby 3.3.8 isolated transcribed timeout and file-validation
smoke: 2 tests, 6 assertions, zero failures/errors. Repository suites NOT_RUN:
git ls-remote confirmed GitHub DNS resolution failure. Signature validation
is not full image decoding; cache size/eviction, refresh queue fairness
and rendered privacy acceptance remain unverified. No TODO closed on partial
evidence, no external model request or production operation.

2026-12-02: Contextual button refinement sweep (shared-010): shared base
and compact controls retain the minimum tap width as well as height;
shared ghost-button and Amber retail/card hover fills require hover-capable
pointers. The source guard now inventories every Rails application root
with an app directory and shared frontend files, rather than three named
apps only. Regression contracts and shared design documentation updated.
Commits `7d03deb`, `59dfe35`, `8066c8d`, `ad5ca4f`, `bcfe6a8`; exact
committed source read back and seven targeted textual checks passed.
Full Rails test suite, CSS compilation and rendered acceptance NOT_RUN:
local git ls-remote failed GitHub DNS resolution; Sass unavailable.
Historical snapshots preserved; shared-010 remains open for rendered proof.
No production operation or external model call.

2026-12-02: MASTER transition-supervision sweep: the external heartbeat
observer now rejects expired receipts and changed process-start identities;
delayed receipts retain their original liveness and phase ages. The wrapper
reconciles a reaped child's matching lifecycle journal before releasing the
mission lease. An interrupted phase is terminalized as crashed, retaining
the active pass transaction for resume. Reconciliation checks dead PID,
scope and claim time, and is idempotent. Regression cases authored.
Commits `b82bc24`, `8f41896`, `8441b5d`, `b080770`, `9721a32`; five
changed files read back. Local Ruby 3.3.8 transcribed heartbeat class smoke:
2 tests, 8 assertions, zero failures/errors. Full journal/mission/transaction
recovery and end-to-end stalled preflight NOT_RUN; git ls-remote still
fails GitHub DNS resolution. No TODO checkbox closed or production operation.

2026-12-02: Reciprocal council arbitration: retain directional KEEP/REJECT
votes per candidate and distinct persona from the last complete comparison
round. Conflicting votes do not count; the judge sees the comparison receipt
and cannot admit a candidate with fewer than two supporting personas.
Minority objections remain visible. Added directional-vote and rejected-
candidate harvest regression cases; removed the superseded headcount helper.
Commits `88a1ffd`, `23df966`, `354555a`, `358c323`, `4037d90`, `f04756b`;
five modified source/test files read back, eight targeted textual checks
passed. Convergence evidence updated in `bdff7a1`. Ruby council suite and
live arbitration NOT_RUN; no repository checkout available in this session.
Persona diversity is not independent model-family diversity, and lexical
deduplication is not proof of material diversity. No TODO checkbox closed,
external model request or production operation.

2026-12-02: Candidate diversity and synthesis: the lexical duplicate
heuristic preserves explicit contrasting operators, numeric thresholds,
negation, direction, code literals, reversed operand order and case-sensitive
file anchors. Directional specialist vote accounting now has one owner
(CherryPick); code-candidate preference and synthesized revisions require
two unambiguous KEEP votes in the latest specialist round. Older approvals
cannot override current rejection, and judge-only suggestions cannot elevate
a candidate. The existing mechanical and runtime gates remain authoritative.
Commits `93c292a`, `3c6dff8`, `9b2ae70`, `067371e`, `9573c87`,
`9ad8413`, `8fecdc3`, `3b69e51`; six source/test files read back.
Local Ruby 3.3.8 isolated transcribed candidate-rule smoke: 2 tests, 16
assertions, zero failures/errors. Full council and synthesis suites NOT_RUN:
git ls-remote still fails GitHub DNS resolution. Text heuristics do not
establish mechanism diversity, persona votes do not establish model-family
independence, and actual synthesis quality remains unverified. No TODO
checkbox closed, external model request or production operation.

2026-12-02: Candidate ranking and budget sweep: fixed the monotonic versus
wall-clock deadline mismatch that could suppress council review and prevent
synthesis. Council allocation reserves the final-verification window plus a
complete baseline and one candidate test set using the actual focused-test
count. Focused trials admit the affordable prefix in ranked order, keeping
deferred slots explicitly blocked; unavailable baselines never authorize
candidate writes. Measured proof ranks ahead of finding count; unknown
verdicts and noncanonical unavailable evidence cannot qualify. Corrected
the trial-error result keyword. Regression cases authored.
Commits `33ea98b`, `fe58de5`, `5ca4b59`, `cad332e`, `d5ba5d0`,
`473be15`, `86f9525`, `f1692f1`; all five changed files read back,
eleven targeted source checks passed before the final reserve refinement,
and the final refinement read back. Local Ruby 3.3.8 isolated transcribed
budget-helper smoke: 2 tests, 8 assertions, zero failures/errors.
Full council, repair, and candidate simulation tests NOT_RUN:
git ls-remote returned exit 128 (GitHub DNS resolution failure).
The affordable prefix is not a complete tournament, and council and
verification wall times remain unmeasured. No TODO checkbox closed,
external model request or production operation.

2026-12-02: Convergence and repeat-failure sweep: ToolBreaker distinguishes
source locations and fingerprints even when diagnostics repeat the same text.
Convergence observations bind a canonical corpus digest and complete-read
flag; different or incomplete corpora cannot extend the pass budget or
report resolved findings, and cannot replace a measured best state when
incomplete. Checkpoint schema 2 retains corpus identity; old checkpoints
require fresh observation. Oscillation fingerprints include severity, and
source progress clears consecutive count and recurrence windows without
disabling exact recurrence detection. Regression cases authored.
Commits `2bc8ef0`, `9f1637a`, `2acdc64`, `45aad50`, `2f3a9ba`,
`dd7f807`, `813d562`; all six changed source/test files read back and
15 targeted textual checks passed. Runtime tests NOT_RUN: local Ruby
3.3.8 available but git ls-remote returned 128, GitHub DNS resolution
failed. Corpus read completeness is not full assessment proof; cross-generation
adaptive convergence and outcome learning remain unverified. No TODO closed,
external model request or production operation.

2026-12-02: Historical outcome-learning sweep: bind adaptive review depth
to the current target's receipt-backed prior instead of raw self-model
event counts. Reject sparse or inconsistent counts; clear prior state before
each attempt and early preflight exit. Raw terminal events remain prediction
telemetry, but verified matching receipts alone update terminal capability
statistics; duplicate and inconclusive receipts do not increment labelled
attempts. Require canonical receipt paths and nonempty run identity. Refuse
missing or malformed prior probabilities rather than coercing them to zero.
Regression cases authored. Commits `3a5635f`, `3bd2107`, `a8627e9`,
`36f8cc2`, `8339904`, `dbfe3da`, `0bad69b`, `ee93d44`, `63246cb`,
`86c58f8`, `07308d2`; ten changed source/test files read back and 14
targeted textual checks passed. Registry evidence updated in `72ab437`.
Runtime suites NOT_RUN: local Ruby 3.3.8 available; git ls-remote returned
128 (GitHub DNS resolution failure). Legacy capability counters were not
migrated and receipt deduplication remains bounded; actual predictive
benefit and cross-generation convergence remain unverified. No TODO closed,
external model request or production operation.

2026-12-02: Shared embed recovery: pending records carry a separate
pending_since timestamp without claiming a provider fetch. The existing
daily refresh retries abandoned pending records after a day; legacy
pending records without a timestamp are immediately eligible. Successful
or failed resolution clears pending_since. The monthly refresh fixture
now explicitly supplies cached-thumbnail state, and a lost-job integration
fixture was added. Commits `1f72eea`, `ad36a98`, `40cc7dd`, `f019ee1`;
four changed source/test files read back. Local Ruby 3.3.8 isolated
transcribed Record smoke with stubbed provider/match: 2 tests, 12
assertions, zero failures/errors. Repository suites NOT_RUN: git ls-remote
failed GitHub DNS resolution. Daily refresh remains capped at 200 queued
records per run; duplicate enqueue prevention and cross-tenant sweep
fairness remain unverified. No TODO closed, external model request or
production operation.

2026-12-02: Resolved checkout/runtime blocker using the existing Vercel
project's ephemeral sandbox (persistent snapshot storage quota exceeded).
HTTPS apt sources and GCC/G++ native dependencies enabled Ruby 3.3.8 and
pinned Bundler 4.0.20. No production deployment or external model request.
At `e701ab347b2d`, actual checked-out suites passed:
RAILS shared link_embed_test (22 tests, 187 assertions), privacy contract
(5 tests, 41 assertions), and MASTER test_convergence_proof (15 tests,
25 assertions); no failures, errors or skips in these three suites.
Receipt aging now uses actual timestamps, rejects corrupt/future proof,
orders equal-time verdicts conservatively, and publishes complete receipts
atomically. Source/test commits `9ea8041`, `608a067`, `63d9ac0`, `e701ab3`.
Canonical `inconclusive_aging` accepted in `970b21a`; checked here.
Constitutional budget failed (7087 lines against 6542; 545 over).
Rails integration/browser proof, full suites and device/provider seams
remain open. Ephemeral sandbox is not a durable replacement for the Mac.

2026-12-02: Documentation completeness accepted after actual pinned-bundle
repository proof at `a7a688219c55`: test_task_contract (74 tests, 262
assertions), test_fix_plan_evidence (15 tests, 70 assertions), and
test_fix_loop_committer (46 tests, 131 assertions); zero failures,
errors or skips. Canonical workstream accepted in `4d32147`.
JSON binary-string encoding deprecation warnings remain for a future sweep.

2026-12-02: Second acceptance batch. Checked nine additional convergence
workstreams after executing their specified focused tests, not merely reading
source. Canonical registry commit `4836eae`. At `ca142a8`: cognition
(27 tests, 74 assertions), outcome benchmark (19 tests, 45 assertions).
At `67834f7`: affect/calibration (15 tests, 40 assertions), dashboard
(13 tests, 78 assertions), quota forecast (18 tests, 48 assertions),
cognition feedback (14 tests, 27 assertions), Dilla corpus focused case
(1 test, 50 assertions), and deterministic Brgen feed ranking
(6 tests, 36 assertions; private bundle sqlite3 2.9.4 exposed to bare Ruby).
All these runs passed with no failures/errors/skips. Fixed stale fixture
contracts for raw terminal telemetry, dashboard failure isolation, and
asynchronous quota refresh in `edb1fff`, `35f8d9f`, `67834f7`.
Initial failing runs were retained as diagnostics. The whole voice suite
still fails its playback diagnostic test; live provider, browser, musical
listening and full-suite proof remain distinct open gates.

2026-12-02: Third acceptance batch. Actual repository checkout at
`03cb437`: interruption/restart (5 tests, 34 assertions), convergence
discipline (23 tests, 84 assertions), MASTER SSRF guard (35 tests,
130 assertions), dynamic HTTP (11 tests, 48 assertions), RAILS
outbound HTTP (42 tests, 130 assertions) all PASS, no failures/errors/skips.
The full fix convergence suite initially reported 10 failures and 3 errors.
Nonfinite/nonreal outcome probability rejection and correct polish lens
namespace fixed in `7b8c32e` and `aa98f5e`; fixture interfaces updated
in `443efbf`. Seven targeted convergence cases rerun at `aa98f5e`
(53 assertions, zero failures/errors/skips), including expired-run
recovery and terminal handling. Canonical restart workstream accepted
in `1100297`. Full convergence rerun and live stalled preflight remain
outstanding; HTTP host egress and STUDIO transport proof remain open.
No production deployment or external model request.

2026-12-02: Fourth acceptance batch. The full /fix convergence suite
at `d157101` passed 158 tests / 643 assertions with no failures/errors/skips,
following the fixture repairs for named repair, explicit trace verbosity,
current corpus, and explicit complete quality evidence. STUDIO Replicate
transport passed 50 tests / 273 assertions at that same revision. Voice
support passed 36 / 163 after diagnostic fixture repair; event census
12 / 70 at `0e9deb6`; event runtime 19 / 76, cognition feedback 14 / 27,
and convergence discipline 23 / 84 at `e343cf3`. Session receipt now
reads a locked snapshot through a public API rather than calling a private
method, does not create missing conversations, and labels telemetry scope.
Replay reader passed 12 / 65 at `7f16cc6`. All listed passing suites
had no failures/errors/skips. Concurrent changes to main were preserved;
each proof is tied to its own tested revision. Canonical proof updated
in `a5e9b36`. Strict event census still has unmatched topics;
session telemetry is process-scoped rather than run-scoped;
unbounded receipt replay and live predictive benefit remain open.
No additional checkbox closed merely because a focused test passed.
No production deployment or external model request.

2026-12-02: Operator-approved limits reassessment. Constitution length is advisory; laws.yml remains unchanged (7041 lines, baseline 6542). Normal repair reports shape deviations and favorable movement without mandatory sponsorship; explicit strict historical audit remains. Full default per-Law run share, zero autofix per-file sleep, and no shared-node load fallback on first container CPU sample. README and agent contract updated. Focused suites: 57 tests, 186 assertions, no failures/errors/skips; full run-budget suite still has unrelated or untriaged regressions and the full repository audit remains open. No production or external model operations.

2026-12-02: Watchdog follow-up. Full run-budget suite changed from 44 tests with six failures and one error to 46 tests / 180 assertions passing. New scan progress prevents false stall termination; duplicate progress cannot extend the window, and string/symbol provider success is treated consistently. Fix time (6 / 6), restart (5 / 34), resource RSS (15 / 16) pass. Total 72 tests / 236 assertions, no failures/errors/skips in the patched checkout based on 57ab112. Agent-contract lint passes with the installed bundle path. No production or external model operation.

2026-12-02: Structural limits follow-up, tested against `46cdfff` with this patch. Sprawl, exact-duplicate and flat-namespace overages are advisory during normal repair, strict on explicit audit; ordinary checks never rewrite historical baselines. Mixed ratchets cannot hide growth. Missing structural anchors, unreadable measurement sources and collapsed instruments still fail; the check chain retains timeout/inconclusive exit codes. Same-checkout duplicate census comparison: 178 sets, identical member-list SHA-256 (9f90fc5e599ebb568f0ae3b3b558be07088131a5e8322c71fbe5c2aa39358060), 6.536s before and 0.592s after grouping by byte size. Full duplicate (6/7), namespace (6/12), refinement contracts (19/59), check chain (77/319) and five focused ratchet tests (5/24) passed: 113 tests, 421 assertions, no failures/errors/skips. Normal and strict census exit codes also verified. Full deep ratchet audit and remaining architectural simplification still open; no production or external model operation.

2026-12-03: Cold pre-repair ratchet audits deferred instead of consuming the startup allowance. Exact valid receipts may be reused; changed-input, empty, malformed, disabled or unreadable cache evidence is explicitly INCONCLUSIVE. Stale receipts remain diagnostic only. The closing proof retains full measurement. Full cache (13/34), check chain (78/327), regression (9/22), and focused ratchet (5/24) tests passed: 105 tests, 407 assertions, no failures/errors/skips. In the isolated sandbox, the actual `measure --deep --cached-only --trees=MASTER --json` with cache disabled returned 3 in 23.795s, naming all five deferred groups; no deep audit claimed. Full final deep audit and broader startup work remain open; production untouched.

2026-12-03: Reduced ratchet preflight's repeated source matching and unnecessary Git fingerprints. Same-checkout original/new data-reach census: 241 findings, matching member SHA-256 d93fd003b9fe7a48a8dd61e72fb373cd52b50a6ad72a75b88ce410313cebd888; 11.125s to 2.222s. Warm installed-bundle `measure --deep --cached-only --trees=MASTER --json` with cache disabled: 21.670s to 12.792s, status 3 both times, 46 rows with identical results except the expected source-line count, five deferred groups. Cold missing receipt no longer fingerprints. Dependency preparation retained. Production untouched; full deep audit remains open.

2026-12-03: Removed repeated AST array allocation in rename discovery and five full law-hygiene report constructions in the measurement register. Same-checkout warm `measure --deep --cached-only --trees=MASTER --json`, cache disabled, improved from 12.617s to 10.285s (status 3 both times). All 46 JSON rows identical; 24 rename candidate members and 16 hygiene members unchanged, five deferred groups. Rename tests 6/17, focused ratchet tests 4/18: 10 tests, 35 assertions, no failures/errors/skips. Full deep audit and end-to-end repair remain unverified. Production untouched.

2026-12-03: Indexed ordinary data-reach identifiers in one pass and skipped definition-free source in rename discovery. Original literal fallback retained for unusual keys; 1210 boundary combinations agreed with the original matcher. Data-reach still reports 241 members with SHA-256 d93fd003b9fe7a48a8dd61e72fb373cd52b50a6ad72a75b88ce410313cebd888. Same-checkout warm `measure --deep --cached-only --trees=MASTER --json`, cache disabled, 9.771s to 8.310s, status 3 both times; all 46 JSON rows identical, five deferred groups. Data-reach 14/92, rename 7/23, focused ratchets 4/18: 25 tests, 133 assertions, no failures/errors/skips. Full deep proof and sub-five-second preflight remain open. Production untouched.

2026-12-03: Consolidated the bare fast gate's duplicate body-line counter into CodeMetrics and aligned size-overage policy with lint:spine (ADVISORY by default, FAIL in strict mode). Singleton-directory lookup uses tracked ancestors rather than pairwise directory-prefix matching: same 44 members, SHA-256 03b03beedb27b6727ff66827f93cbdb5183042436d408e24c197d715fa425a66; ten warm calls 0.2043s to 0.0409s. Refinement suite 21/63 and focused bare gate 1/16 passed; actual bare gate still reports unrelated required failures, including stale law index. Experimental shared AST summaries discarded: alternating old/new command timings 8.185/7.938/9.340/8.037s did not justify added complexity. Sub-five-second preflight and full closing proof remain open. Production untouched.

2026-12-03: Fixed bare law-dictionary rebuild: lexical constitutional section access now works without runtime boot and the temporary accessor is removed after loading. All dictionary consumers use current-source projection; missing, malformed or stale saved JSON rebuilds read-only, fast gate reports ADVISORY only after successful rebuild, strict mode still rejects projection drift and invalid sources fail. Explicit reindex is atomic. Export kit carries the actual fingerprinted inputs and shared counter. Fresh bare process rebuilt 569 laws in 0.207s (single measurement). Focused bare tests: 8/48, no failures/errors/skips, including exported-kit fingerprint and invalid source rejection. Tracked generated JSON not rewritten; strict export freshness remains a separate explicit operation. Full deep proof and sub-five-second preflight remain open. Production untouched.

2026-12-03: Isolated bare lexical corpus helpers and constants from the live runtime and earlier corpora; catalogue and lexical section reads use one document. Repeated current-index lookups reuse the last source-derived JSON projection only for an exact input fingerprint, with independent caller results; explicit exports still rebuild. Same-checkout comparison: 569 dictionary rows, 19 detectors and skipped registry, 30 findings over four sampled files identical. Ten lookups 1.721s to 0.258s (single paired benchmark); constant-redefinition warnings 90 to zero. Focused bare suite 15/71, no failures/errors/skips. Stale and changed-source, private helper, mutable result and export regressions covered. Full deep proof and sub-five-second ratchet preflight remain open. Production untouched.

2026-12-03: Updated regression comparison for current ratchet rendering with explicit direction/blocking fields, exact numeric deviations, fixed/up/down directions, advisory filtering, stable numeric identities and conservative handling of unreadable or absent evidence. Partial pre-repair ratchets contribute only measured numeric failures; incomplete baselines still not cached and unmeasured final stages still block. Baseline fingerprints include repo-wide inputs when global measurements are selected, and strict policy. Check regression 17/42, check chain 80/330, focused ratchets 5/22: 102 tests, 394 assertions, zero failures/errors/skips. Actual rendered row comparison: 0 regressions when both required rows improve, 2 when both worsen. Full deep and end-to-end proof remain open; production untouched.

2026-12-03: Batched ratchet-group Git fingerprints, including untracked file modes and symlink identity/referent bytes; fresh measurements compare starting and closing fingerprints and refuse mixed-input receipts. Same-checkout ten three-tree fingerprints: 90 to 30 Git calls, median 34.9ms to 21.3ms, total 0.3774s to 0.2224s. Group key version changes once. Rails source receipt uses its own selection independent of the outer ladder; cross-tree checks retain repository-wide inputs, deploy revision matters even on empty commits, alternate CHECKS_FILE disables reuse. Do not narrow the Rails runner to MASTER/RAILS: it also reads OPENBSD and live evidence. Ratchet cache 18/51, regression 17/42, check chain 83/338: 118 tests, 431 assertions, zero failures/errors/skips. These benchmarks cover fingerprinting, not the full ladder. Live state dependencies, sub-five-second preflight and full end-to-end proof remain open. Production untouched.

2026-12-03: Default /fix baseline and closing ladder no longer repeat the standalone sprawl and duplicate censuses already measured in the ratchet register. Explicit stage selections and standalone ladder unchanged. Real corpus parity: 44 lone directories, 1 stutter, 0 vague names, 8209 tracked files, 1005 tracked directories, 178 duplicate sets; register count/member/ceiling matches standalone, missing anchors and collapsed corpus remain blocking. Spine counts and members reuse one observation; failed executable listing no longer silently passes. Standalone pair timings 0.551/0.510/0.509s, two fewer subprocess launches per default proof phase. Check chain 84/380 and focused ratchets 6/30: 90 tests, 410 assertions, zero failures/errors/skips. Actual cached-only register 46 rows, five deferred, status 3 as intended. Full deep proof and sub-five-second preflight remain open. Production untouched.

2026-12-04: Selfcheck observations now use exact repository-tree receipts, including zero, without inventing a recorded ceiling. Deep subprocess rows parse complete counts, reject conflicting counts and inconsistent exits, and suppress implicit RATCHET writes. Restored missing LawMap.untraced_laws query: actual law-trace task reports 89 untraced against 88 recorded (required overage retained, not waived). Focused ratchets 7/55, cache 20/57, check chain 84/380, law map 22/94, regression 17/42: 150 tests, 628 assertions, zero failures/errors/skips. Cold actual selfcheck did not complete within a 75s sandbox diagnostic bound (exit 124; last trace in scanner linter prefetch). No live selfcheck receipt or full pipeline performance claim. Next: inspect linter prefetch and redundant severity scans. Production untouched.

2026-12-04: External-linter prefetch hashes shared inputs once per batch boundary, includes the selected fallback config, rejects changed source/configuration and missing RuboCop file entries, validates linter exits and does not prefetch the worktree for staged overrides. Revised cache key invalidates previous lint receipts once. Controlled 200-file benchmark with synthetic complete linter report and real copied configuration/lock: old/new/new/old 0.1453/0.0707/0.0701/0.1393s, shared input digests 800 to 4, 200 receipts each run. This measures bookkeeping, not linter execution or full selfcheck. External-linter suite 25/61 and selfcheck suite 7/13: 32 tests, 74 assertions, zero failures/errors/skips. Broad severity pruning deferred because deterministic findings influence semantic scheduling. Cold selfcheck, full deep proof and sub-five-second preflight remain open. Production untouched.
