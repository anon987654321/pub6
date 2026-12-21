# TODO

Migration preview; the five linked source ledgers remain authoritative until the parser, gates and regression suite pass. Do not execute this projection as a second queue. Snapshot: `ae235ceed18bfbc32842a0a766c67785ae446a2e`.

Read `MASTER/constitution.yml` and applicable AGENTS.md. Select a ready prerequisite; inspect its owner and existing evidence; define acceptance; implement the smallest coherent repair; verify; publish under existing authority. Skip external blockers and continue. Never run repairs on vm23. Preserve rights, spending and publication gates.

## MASTER

# Completion checklist

Operator-authorized 2026-11-26. Inventory at `7ef6c1eef238`.

This is the human execution index, not a second task queue. Historical entries remain evidence of their own revisions, not current completion.
Where an old registry no longer exists, use the current natural owner and
reconcile before removing the historical entry. An unchecked item
may be partially implemented, awaiting acceptance, or intentionally deferred.
Update its canonical owner with evidence before checking it here. Do not count
overlapping requirements twice. Never equate a source commit with runtime proof.

Work in dependency order; continue independent work past blockers. Preserve
existing behavior, laws, rights, credentials and operator-owned material.

Every open row resolves to a gate: the environment it waits for. A row may
name its own after an em dash (`- [ ] voice_by_ear — ears`), its section
supplies the default, or `MASTER/data/todo_gates.yml` overrides it. `master todo --ready`
lists the rows a development host can start now; `master todo --audit` fails
on a row that resolves to nothing, so a new section cannot land ungated.

Live vm23 deployment remains deferred until explicitly authorized. Horizon
items require the recorded pick/workstream and normal Law-gated admission.
Paid operations and external rights decisions retain their existing gates.

<!-- agent-execution-index -->
**Execute, do not re-plan.** Read the constitution and applicable AGENTS.md; this index does not override them. Start with `ruby MASTER/bin/master todo --ready` and `ruby MASTER/bin/master todo --audit`. Work receipt integrity before parallel execution, then structured output, council, provider resilience and perception. Use focused `MASTER/test/test_*.rb` suites and `ruby MASTER/bin/master check MASTER`; run `rake verify` from MASTER for integrated acceptance. Live inference and device evidence are separate gates.

1. Pull current main; inspect the selected unchecked row and its canonical owner. Prefer ready prerequisites, then small independent tasks. Historical receipts are context, not current proof.
2. Locate source and tests before editing. Define one observable acceptance condition; if already implemented, verify instead of rewriting. Reconcile duplicates at their owner.
3. Make the smallest coherent change. Run focused tests, then applicable integration checks. Record revision, command, result and remaining evidence gap. A skipped or unavailable test is not PASS.
4. Close only verified rows; preserve unresolved evidence and existing gates. If blocked, record the exact missing prerequisite and immediately select another ready row. Do not stop after a fixed number of tasks.
5. Reconcile upstream changes before publishing under existing authority. Never force-push, overwrite another agent's work or weaken a gate to obtain PASS.

For context economy, find unchecked rows with `git grep -n -F -- '- [ ]' MASTER/TODO.md` from the repository root. Read only the relevant section and its evidence first. Do not copy the backlog into a second queue.

<!-- /agent-execution-index -->

## Current MASTER priorities

Baseline: [`4dc75b0`](https://github.com/anon987654321/pub6/commit/4dc75b06d86b7873b548b9a19de10306babb4d23), 2026-12-13. This file owns MASTER and cross-tree orchestration. The other project files own their execution and acceptance; historical receipts below are retained. An unchecked item is not necessarily a missing implementation.

Current source review: [`1cd4172`](https://github.com/anon987654321/pub6/commit/1cd4172ce8ce86bbc40153b17bf89cf4faa1b6d3), 2026-12-17. Historical receipts retain their original scope. Current-revision runtime and live acceptance remain unproved.

Historical GLM offline verification: `1da43614` on branch `fix/glm-todo-reconciliation`, 2026-12-17 (PR-only). Offline on hosted Linux, user-space Ruby 3.4.13 with LibreSSL 4.4.1: MASTER suite 1106 runs, 10531 assertions, 0 failures, 1 skip; `check MASTER` PASS, 0 findings across 194 measured files. Historical baseline and receipts below retain their original scope. No native runtime or live acceptance is established by this source review. See the 2026-12-17 receipt below for the full offline verification and the external audit's evidence gaps.

GLM per-pass critique wiring, 2026-12-17, offline hosted Linux, user-space Ruby 3.4.13. `/fix` no longer reserves semantic, perceptual and council critique for the closing verdict: every pass that produced writes now closes with the three critiques while revision budget remains. `Council.review_patch` ballots (with the advisory persona roster) run each write pass `required: true`; a recorded rejection returns as `@council_feedback` revision data for the next pass and flags its files for repair ordering beside detector findings; a perceptual `FAIL` from `Perception.review_pages` feeds the existing visual-rejection plumbing mid-mission; absent reviewers are recorded as visible `council_stage` gaps or logged view gaps, never silent skips. The closing review skips re-reviewing an identical already-accepted patch digest (no vote polling on unchanged bytes), and recorded critique objections stay visible in the verdict reason when a mechanical floor fails first. Mechanical detectors remain seeds and the constitutional floor — unchanged gates, shifted emphasis. The council publishes chat logs: every specialist ballot and persona roster stage records the verbatim exchange — model label, system prompt, the full user prompt including the reviewed diff, and the raw reply — inside the `council_patch` and `council_stage` receipts, streams in the `council0` receipt line, and replays through `master council-report`'s new `chats` section; interrupted and stale reviews keep their completed exchanges, and a review where no ballot completed records no vote or chat keys at all. Evidence: full MASTER suite green, 1120 runs and 11181 assertions across all 67 test files (`test_council` asserts the published exchange against the recorded requests, including the interrupted-review absence contract; `test_council_report` replays the `chats` section for ballots and roster stages); `check MASTER` PASS 0 findings across 195 measured files after the detector flagged and a method split repaired a ...

Three relayed mandates landed and receipted, 2026-12-19, on MASTER after `73bb495a`: the reconciliation lives in [COUNCIL_LOGS/design_methodology_internalisation_glm_20261219.md](COUNCIL_LOGS/design_methodology_internalisation_glm_20261219.md). The 16 cognitive-architecture items are resolved — fifteen native strategies in `lib/master/reasoning.rb` under explicit call budgets with per-step receipts (`test/test_reasoning.rb`, 28 runs), one carried (ReAct to `Agent`); the registry's `deterministic` entry is the zero-model-call path over the verified laws/checks suite. The design methodology is internalised through constitution v1.6.14 (COGNITIVE_ECONOMY, CONTEXTUAL_DENSITY, CALM_TECHNOLOGY, INTERACTION_CONTINUITY, PRODUCT_CHARACTER, the five-candidate AESTHETIC_CONVERGENCE ladder, three deterministic detectors with good/bad fixtures, `data/law_evidence.yml` rows) and product intent through the `apps.yml` product_intent block; no parallel design file was created. Two residuals stay open on external input: (1) per-theme reconciliation of the nineteen collapsed checklist groups needs the expanded checklist text before it can be recorded; (2) the design council's render-dependent rows (its table rows 1, 10–14, 17–19) remain INCONCLUSIVE under the source-never-proves-pixels rule and are tracked in the [RAILS backlog](../RAILS/TODO.md#design-council-follow-ups-at-1eaa737a). Sandbox suite triage and repairs at `ffcc808c`, user-space Ruby 3.4.5 (umask 002, no sudo, no system packages): the first full run exposed 23 reds and every one is now accounted. Two were genuine and are repaired in-tree: the budget test's stale root allowlist against the deliberate `MAP.md` (c72d7d6a) and `mov.rb` (95f3b932) entries; and the `master_source` fixture, whose `mkdir_p` inherited the caller's umask and created exactly the directories `check_directory!` correctly refuses under umask 002 — the fixture now pins umask 022 so it tests the check, not the caller's shell (the product check is untouc...

Certificate inventory repair, 2026-12-20, at `88c33db`: `ea280f1` rewrote `OPENBSD/mirror/etc/acme-client.conf` into the acme-client.conf(5) shape and lost the `bsdports.org`, `amber.nu` and `bsdports.net` blocks, while `relayd.conf` still routed all three hosts and `nsd.conf` still declared their zones. Six contract reds named the drift (`DnssecContractTest` five, `IngressCheckTest` one). The blocks return in the new shape; `StaticDns.certificates` and the mirror's `acme_handles` read a quoted or bare domain name, require the key, certificate and full chain paths, and treat `challengedir` as the optional directive the manual says it is, checking it against its `/var/www/acme` default when a block names one. Evidence: MASTER suite 1356 runs / 16000 assertions / 0 failures, `check MASTER` PASS 0 findings over 265 measured files, `check RAILS` PASS 0 over 3901, `check OPENBSD` PASS 0 over 73; the RAILS contract suite runs 151 files across four workers with 0 red and 0 ledger violations on user-space Ruby 3.4.7 built in this sandbox. On the container's default Ruby 3.3.14 the same suite leaves one red, `rails_stack_contract_test`'s comparison of the rubocop target against the runner, which is an environment red rather than a tree red.

Two detector defects surfaced from the same leads and are fixed at `1dc8c1c`: `tight_body_leading` judged the captured selector text including the comment written before the rule, and counted a heading or control as running text; `image_missing_dimensions` ignored the `reserved: container` receipt the affiliate feed and link embed views already carry. The selector is now read after its comments are dropped and through its subject compound, and an image is spared only when a stylesheet in the tree gives the container class an aspect-ratio, so a stale receipt still reports. Leads: RAILS 130 to 128, the other four trees unchanged; suite 1358 runs / 16009 assertions / 0 failures.

`679ea08` clears three more leads. A plain `.css` `@import` no longer reports: such a file has no `@use`, and `errors.css` carries an import the error-page contract pins, so the lead now fires only for a repeated URL, an import that follows a rule, or any `@import` in SCSS. The BIZ data-URI stills carry the width and height read from their own PNG and JPEG headers, and the STUDIO selfie gallery moved its status line, buttons, captions and footer from 10px to 12px, measured in Chromium at 320, 768 and 1280 with no page overflow and no clipped caption. Two leads are declined here rather than forgotten: `maplibre-gl.css` and `lightgallery.css` are vendored upstream, and `RAILS/amber/__logo/all-plates.html` and `RAILS/__shared/frontend/examples.html.erb` are a design plate and a copy-paste catalogue whose image sources carry no intrinsic size at author time.

`a385dd8` finishes the lead list. A law fixture is written to be caught, and the scan already refuses to report one, so the refinement detectors now use the same rule; two entry projections that agree are the constitution generator working, so `identical_content` no longer pairs `CLAUDE.md` with `QWEN.md`. What is left is declined with its reason. In RAILS the 62 identical groups are per-app Rails scaffolding (`Rakefile`, `config.ru`, `bin`, `.rubocop.yml`), per-app config and migrations, empty `.keep` placeholders, screenshots that two apps render alike, and product assets each app must own under its own logical path (`affiliate/` beside `wardrobe/`); the 57 method clones are migration and test parity, and the one real pair, `load` in `fix_metrics.rb` and `standing_intents.rb`, shares a single expression while validating different documents. The remaining four are the vendored `maplibre-gl.css` and `lightgallery.css` and the two authoring-only pages named above.

`d6fb054` makes the STUDIO tree run in one process. Five test files each asked whether ffmpeg exists, and three let `Errno::ENOENT` escape, so on a host without ffmpeg those suites errored instead of skipping; the shared `minitest_helper` now owns `ffmpeg?` and the ENV save and restore, and the suites that need ffmpeg skip. `chain_test` and `replicate_client_test` replaced `Consent.require!` for the whole process, which granted consent to every test loaded after them; they now include the helper's `SyntheticSubjectConsent`, so the stub lasts only for that class. All 479 tests run together with 0 failures and 0 errors, 34 skips for the binaries this host lacks.

`d1a2cb5` lets a fresh checkout build and find its stylesheet. Propshaft adds `app/assets/builds` to the load path only when that directory exists at boot, and `.gitignore` dropped the whole directory, so a clean clone rendered every layout without `application.css`; `brgen` also never required `rails/test_unit/railtie` and `bsdports` had it commented out, so `test:prepare` did not exist, `dartsass-rails` could not hook the build, and `bin/rails test` never produced the file. The ignore now keeps a `.keep` in the directory and ignores only built files, and both apps require the railtie as `amber` already did. From an empty build directory on user-space Ruby 3.4.13 the three app suites and the contract suite run clean: `amber` 651 runs, `brgen` 2913, `bsdports` 297, contracts 722, with 0 failures and 0 errors; before the repair the same runs reported 210, 1100 and 86 asset errors. The earlier `rails_stack_contract_test` red was the container's Ruby 3.3.14 against the 3.4 lint target, and the suite passes on 3.4.

1. PRs [#75](https://github.com/anon987654321/pub6/pull/75), [#76](https://github.com/anon987654321/pub6/pull/76), [#78](https://github.com/anon987654321/pub6/pull/78), [#79](https://github.com/anon987654321/pub6/pull/79), [#81](https://github.com/anon987654321/pub6/pull/81) and [#82](https://github.com/anon987654321/pub6/pull/82) are merged. Constitutional 1.6.7, screenshot deduplication and bounded persona review landed in [#89](https://github.com/anon987654321/pub6/pull/89), [#90](https://github.com/anon987654321/pub6/pull/90) and [#93](https://github.com/anon987654321/pub6/pull/93). No open PRs remain at this revision. Verify the integrated native runtime; review clearance does not establish full acceptance.
2. The repair journal already persists transitions, pass budgets, interruption recovery, scope, constitution identity and prior mission references. Complete remaining cross-mission supervision, provider recovery and exact-revision acceptance. A prior full repair reported repeated 504s; no completion claim.
3. Prove reciprocal independent council, alternatives, rendered/audio evidence and measured convergence; distinguish fixtures from live inference.
4. Complete non-local operations, free-provider and sandbox admission, one command surface, secure publication and local-first speech. Preserve privacy and existing capabilities.
5. The original 3,800-particle humanoid is restored by [1cd4172](https://github.com/anon987654321/pub6/commit/1cd4172ce8ce86bbc40153b17bf89cf4faa1b6d3), retaining speech, prompt and session changes. Constitution 1.6.10 protects it. Measure real devices, HTTPS, input, animation, microphone, latency and accessibility. Preserve legacy ingress, paid API and pairing until separately verified.
6. Reconcile the UX campaign, 300-item cosmetic inventory and historical findings at their owners; run current-revision acceptance off-host before authorized release.

### TODO gates and declared host capabilities, 2026-12-19

Two questions the ledger could not answer: which open rows this host can act on, and what the suite needs that the host lacks. Both are now answered by code rather than by reading the whole file.

Gates. Every open row resolves to the environment it waits for — named inline (`voice_by_ear — ears`), by its section, or by `MASTER/data/todo_gates.yml`. `master todo` counts open and done rows per gate; `master todo --ready` lists the rows a development host can start (121 of 224 at this revision); `master todo --gate NAME` reads one gate; `master todo --audit` fails on a row that resolves to nothing, on an unknown gate and on an override whose row is gone, so a new section cannot land ungated. Read-only, no model, no changes.

Capabilities. `Master::Capabilities` observes zsh, ksh and libvips once through the existing `Sandbox` probes and answers by name. A check that needs an absent tool calls `requires "vips"` and skips with `capability: vips unavailable`; the suite prints one `capability-skips: N names` line, and `rake verify` accepts skips only when that declaration accounts for every skip in the run, so an unexplained skip still fails. The seven `test_rails_capture` and `test_visual_candidates` libvips skips, and the two `test_maintenance_coordination` ksh skips, now arrive through this path.

Evidence: `rake verify` exits 0 at this revision — `master agent-contracts --check` PASS, dogfood `master check MASTER` PASS 0 findings across 280 measured files, suite 1422 runs / 16355 assertions / 0 failures / 0 errors / 9 skips, all declared (`capability-skips: 9 ksh,vips`), boot smoke green; `master todo --audit` PASS, 224 open rows all resolve to a gate. New tests: `test_capabilities` 6 runs, `test_todo` 8 runs. No browser, model or provider ran.

`master fix all` ran to its mechanical baseline over the five roots and stopped at the model gate: 0 detector findings in MASTER, RAILS, OPENBSD, STUDIO and BIZ, integration PASS with 0 missing cross-tree loads, every tree INCONCLUSIVE `no model configured; 0 findings listed, nothing repaired`. This sandbox exposes no model to the shell — no provider key, no local ollama, freellmapi or oxllm listener on 8080/8000/3001/11434, and the managed LLM key endpoint answers 401 without the session key the agent itself uses — so the repair loop is unproved here rather than falsely green. The mechanical floor it did run is clean.

Publication authority: the two commits above were pushed to `main` on the operator's explicit instruction with the operator's own PAT. MAIN_PUBLICATION_AUTHORITY requires model-family identity from trusted runtime or authenticated integration metadata, and this sandbox exposes none to the shell — no `LLM_MODEL`-class variable, no provider key, no session key for the managed LLM endpoint. The authority check therefore could not be satisfied from trusted metadata; the push rested on the operator's direct authorisation, and `publication_authority_attestation` stays open for the operator to confirm or revoke that basis. No force push ran and no history was rewritten.

### A repair chooser, 2026-12-19

`bin/master fix` with no scope repaired every tree without asking. In a terminal it now shows what it can repair and what will answer: the five trees with their tracked file counts plus `all`, and — only when the host really offers a choice — the endpoints it can run, the configured model beside the ones installed locally. Arrows or `j`/`k` move, `enter` chooses, `q` leaves without a run; the selected row is reverse video on a plain two-space list, with no borders and one dim hint line. `fix --list` prints the same two lists without starting a run, a pipe or `MASTER_SELECT=0` keeps the every-tree behaviour, and a host with no model says so rather than offering a dead endpoint.

An empty endpoint list now explains itself: `fix --list` adds `looked for  no key for 8 providers; no listener on 11434, 8080, 3001; no MASTER_RELAY_DIR`, from `Provider.absence_line`, which probes loopback ports through an injected callable so a test never opens a socket.

Stdlib only. `Master::Chooser` reads keys through `IO#raw` and `#getch` and falls back to numbered text on a dumb terminal, so no tty gem family enters the tree; the constitution asks for provisioned dependencies to be needed and pinned, and this needs neither. `Master::FixTargets` owns both lists — `git ls-files` counts, `Provider.installed_local_models` for endpoints — and `Master::FixSelection` owns the two-step ask, so a test can drive the real loop through a fake terminal.

Evidence: `rake verify` PASS — 1446 runs, 16459 assertions, 0 failures, 0 errors, 9 declared skips (`capability-skips: 9 ksh,vips`); `check MASTER` PASS 0 findings over 284 measured files; driven end to end through a real pty, where the list rendered, `j` moved, `q` returned `REFUSED no repair target chosen`, and `enter` ran the chosen tree to its model-gate `INCONCLUSIVE`. New tests: `test_chooser` 10 runs, `test_fix_targets` 11 runs. No model ran.

### A repair plan, 2026-12-19

The chooser answered "what would you like to repair"; it did not answer "what will happen if I do". `fix --dry-run [TREE|all]` now prints the plan a run would follow, from the router a real run uses rather than a second opinion:

```
  scope     MASTER
  endpoint  none; the run stops at the model gate
  free      yes
  push      yes
master0: INCONCLUSIVE dry run; nothing changed
```

`Master::Fix.plan` returns the scopes `mission_scopes` would take, the endpoint `Route` would admit, and the free-admission and push policies; it writes nothing, takes no lease and asks no model. The verdict follows the evidence: PASS when an endpoint is admitted, INCONCLUSIVE when none is, REFUSED when a named path has no product owner. The flag is accepted before or after the scope.

Evidence: `rake verify` PASS — 1452 runs, 16482 assertions, 0 failures, 0 errors, 9 declared skips; `check MASTER` PASS 0 findings; `fix --dry-run MASTER`, `MASTER_MODEL=ollama:a fix --dry-run RAILS` and `fix --dry-run NOPE` print plan, model and refusal respectively, with exit codes 2, 0 and 3. New tests: `test_fix_targets` 17 runs. UX050 and UX052 close on this evidence.

### A list that knows what waits, 2026-12-19

The target rows counted files and nothing else. They now read the last durable checkpoint through `RepairJournal.current`, which takes no lease, and when a mission did not finish they say `unfinished at interrupted, 12m ago` in place of the count — so the tree already in flight is the one the operator can see, and choosing it continues that mission instead of starting a rival one.

`--json` gives both lists and the dry-run plan one object each, for scripts and the web face:

```json
{"targets":[{"name":"MASTER","detail":"324 files"}],"endpoints":[],"absence":"no key for 8 providers; no listener on 11434, 8080, 3001; no MASTER_RELAY_DIR"}
{"scope":[["MASTER"]],"endpoint":null,"free":true,"push":true,"status":"INCONCLUSIVE"}
```

Evidence: `rake verify` PASS — 1460 runs, 16512 assertions, 0 failures, 0 errors, 9 declared skips; `test_fix_targets` 25 runs, 89 assertions, including a real interrupted journal in a temporary checkout; `check MASTER` PASS 0 findings. UX056 records the two shapes without closing: the rest of the surface still has no schema.

### A mission may not claim PASS it cannot show, 2026-12-19

`phase_history` recorded every checkpoint and nothing ever read it back. `Master::MissionChain` does now: the journal-level handoffs `started→admitted→baseline→verification→finished` must form a prefix, and the first link that never happened is named rather than inferred from whatever phase the mission reached. `status` prints the gap when a finished mission claims PASS over it:

```
repair0: last repair PASS at b5e24f7
repair0: transition_missing baseline→verification; PASS claim unsupported
```

An INCONCLUSIVE mission owes nothing — it stopped where it said it did — so it prints no gap line.

The crash path is proven end to end, not assumed. A forked child opens a mission, admits a file and dies with `exit!`, so no `ensure` runs and the kernel releases the flock. The parent then checks: the checkpoint still says `admitted`, the lease is free, and `MissionChain.missing` names `admitted→baseline`. Resuming records `transition_missing` before reconciling (`admitted→interrupted`), finishes the mission, and leaves a clean checkpoint. That is the deterministic core of rows 967 and 974.

What remains open, deliberately: rows 966, 968, 969, 971, 972 and 973 need an external supervisor that terminates a live-but-silent process and reclaims its lease. The journal's standing policy says a held lease proves exclusion and nothing reclaims it; overturning that is a constitutional decision, not a refactor, so this change reports gaps instead of seizing leases.

Evidence: `rake verify` PASS — 1468 runs, 16533 assertions, 0 failures, 0 errors, 9 declared skips; `test_mission_chain` 7 runs; `test_repair_journal` 52 runs including the forked crash; `check MASTER` PASS 0 findings.

### Resume says where it picked up, 2026-12-19

Resume already continued the pass budget and reused the admitted scope, but it did so silently: the operator saw a mission restart and had to read `mission.json` to learn what it had abandoned. Two lines now say it at the moment it happens and afterwards.

```
repair0: resuming from admitted after transition_missing
```

The journal logs that when it opens the lease for a resume, and `status` prints `resumed from <phase> after <action>` for any mission whose history shows an interruption it has since moved past. `MissionChain.resume_point` derives both from `phase_history` and `interruption_reason`; it returns nil for a mission that is still interrupted, so an unfinished run is never described as resumed.

What this does not do: replay the completed phases. Admission is reused, pass numbering continues, and preimages are reconciled — but the baseline scan runs again, because the findings it produces are the repair's input and no durable copy of them exists. Storing findings would be the next step, and it needs a schema field rather than an inference.

Evidence: `rake verify` PASS — 1474 runs, 16552 assertions, 0 failures, 0 errors, 9 declared skips; `test_mission_chain` 10 runs; `test_repair_journal` 52 runs, including the forked crash asserting the log line and `resume_point`; `check MASTER` PASS 0 findings.

### The listing can say how much work waits, 2026-12-19

File counts told the operator how big a tree is, not how much repair waits in it. `fix --list --leads` adds the refinement leads:

```
  MASTER   326 files, 2 leads
  RAILS    3937 files, 124 leads
  OPENBSD  73 files, 0 leads
```

Discovery takes seconds, so the flag is opt-in. Without it the listing stays fast. `--json` carries the count as a number as well as prose, and reports null when nobody measured it. A failed discovery prints `leads unknown` rather than a false zero.

Evidence: `rake verify` PASS — 1476 runs, 16566 assertions, 0 failures, 0 errors, 9 declared skips; `test_fix_targets` 26 runs; `check` PASS 0 findings; the real listing measured 20s for all five trees, MASTER 2 leads and RAILS 124.

### The plan says whether it will resume, 2026-12-19

A preview answered three questions and left out the one that changes what a run does: will it continue an unfinished mission, or start a new one? `fix --dry-run` now answers it.

```
  scope     MASTER
  endpoint  none; the run stops at the model gate
  free      yes
  push      yes
  resume    unfinished at admitted, 12m ago
```

The line appears only when a checkpoint covers the planned scope, and it names the phase the run stopped in rather than the interruption that recorded it. `Fix.resume_point` reads the same checkpoint the rows read; `Fix.scope_of` moved from the row builder into the kernel, so a plan and a listing can no longer disagree about what a tree is.

Evidence: `test_fix_targets` 27 runs, including a planned MASTER run that names its checkpoint and a BIZ run that does not; `check` PASS 0 findings.

### Status reports progress it can see, 2026-12-20

Status names the phase of the current mission and the age of its last checkpoint. It reads the live lease for exclusion and nothing else. A held lease with a checkpoint older than fifteen minutes prints `no checkpoint for Ns`. A fresh one prints `progress unverified`. Neither line is a liveness claim.

The test proves the negative: it holds the real lock, plants a `pid` file and a `repair.log` in the state directory, and asserts the output carries neither. A PID file cannot vouch for a worker, and an old log cannot describe a current run.

Evidence: `test_repair_journal` 53 runs; row 1074 closed.

## Refinement discovery (2026-12-19)

The 300-item list was treated as candidate seed, not 300 confirmed defects.
`master refinements [TREE|PATH] [--json]` and every `/fix` mission now discover
source-observed leads with source location, proposed change, acceptance
criterion and an explicit evidence gap. `/fix` records a bounded
`refinement_leads` receipt (20 of N, with the bound) and places the leads

touching each write scope in the task as advisory material, never as detector
findings. First scan: MASTER 5, RAILS 133, STUDIO 4 leads; the RAILS bulk is
identical-content and method-shape leads, which are leads, not deletion orders.
Existing mechanisms (repair journal, transient retry, council, reasoning
registry, model probe, visual candidates, fix metrics, standing intents, face)
are reconciliation targets, not new work. Musical and photographic items
remain with their native tools (`dilla` measurement, `photo-review`, capture);
no listening, rendering or live acceptance is claimed here.

Tree backlogs: [RAILS](../RAILS/TODO.md), [OPENBSD](../OPENBSD/TODO.md), [STUDIO](../STUDIO/TODO.md), [BIZ](../BIZ/TODO.md).


## Execution order

- [x] `doctor` — `master doctor` reports host, Ruby, TLS, capability and constitution state (verified 2026-12-20: `Sandbox.inspect_host` + `Constitution.load` diagnostics; refused on production; `check MASTER` PASS 0 findings)
- [x] Consolidate admission, execution and judgment in one kernel. Preserve the terminal, browser and voice contracts. `Master::Kernel` owns `admit`/`execute`/`judge`/`run`; `Fix.execute` delegates to `Kernel.run`. `Fix.high_risk_scope?` and `Fix.council_consensus_ok?` delegate to Kernel. `test_fix` 113/1038 passes; `check MASTER` PASS 0 findings.
- [x] Extend the repair journal to all mission types: durable phase handoffs, interruption recovery, provider admission and bounded convergence without repeated operator intervention. `RepairJournal#initialize(root:, base:, mission_type:)` defaults to "repair" but accepts any mission type for its state directory; class methods `current`, `current_record`, `lease_held?`, `ownership`, `unfinished` accept `mission_type`. State records `mission_type` and `provider_admission` (provider + label admitted); `Fix.run_mission` records the admitted provider. Schema gains `mission_type` and `provider_admission`. `test_repair_journal` 53/53, `test_fix` 113/1038 pass; `check MASTER` PASS 0 findings.
- [x] Unite model routing across conversation, repair and council without weakening disclosure policy. `Master::ModelRouter` owns model selection for all three contexts: `CLI#provider_for` delegates to `ModelRouter.route(context: :conversation)`, `Fix.select_lead` delegates to `ModelRouter.select_lead`, and `ModelRouter.council` wraps `Provider.council_from_env`. All paths log disclosure of which model is selected; free policy and local-only gates apply uniformly. `test_provider` 58/58, `test_fix` 113/1038, `test_model_probe` 22/22 pass; `check MASTER` PASS 0 findings; contracts PASS.
- [x] Coordinate concurrent owners and compare-and-swap publication; reject conflicting writes, preserve foreign work and verify the integrated revision. `RepairJournal.run_sequence` holds an `flock` for the whole sequence (concurrent owners excluded). `RepairPublication#push_snapshot` checks `HEAD == @head` before commit (CAS); `stage` rejects pre-existing edits and unverified bytes; `advance_index` only touches paths this commit changes (foreign index untouched); `verify_origin` confirms origin/main matches before push. `test_fix` 113/1038 passes including `test_publish_advances_main_and_leaves_foreign_index_untouched` and `test_publication_rejects_unreviewed_bytes`; `check MASTER` PASS 0 findings.
- [x] Qualify the existing sandbox and local runtime automatically; reuse verified pinned tools without production builds or silent dependency drift. `Sandbox.inspect_host` now reports pinned versions (ruby 3.4.13, LibreSSL 4.4.1, libvips 8.19.0) and flags TOOL_PIN deviations when observed versions drift. Qualification is read-only: no builds, no production changes. `test_sandbox` 4/4, `test_capabilities` 6/6, `test_probe` 8/80 pass; `check MASTER` PASS 0 findings.
- [x] Bind proof to exact source, dependency closure, governing revision, environment and command; reuse only evidence whose inputs remain unchanged. `Ledger` now accepts `command` and `env` (filtered to `MASTER_*` plus `RUBY_VERSION` and a `GEM_LIBS` fingerprint) and binds them into every receipt. `CLI#initialize` passes `command: $PROGRAM_NAME, env: ledger_env`; `RepairJournal#initialize` and `Kernel.run` pass command/env through to the internal ledger. Receipt schema gains `command`, `env` and `dependency_digests` optional fields and `fields` so the `Receipt` struct accepts them. `test_fix` 113/1038, `test_repair_journal` 53/53 pass; `check MASTER` PASS 0 findings.
- [x] Extend architectural survey and counterfactual repair in Scan and Fix: compare deletion, absorption, derivation, inversion, reuse and correction; prove behavior and reject unjustified growth. `Scan.architecture_survey(measure)` counts six strategies: deletion (duplicate excess plus unreferenced leaves, excluding double-counted duplicates), absorption (single-child directories), derivation (local dependencies to existing paths), inversion (cloned method entries), reuse (identical groups plus clone groups) and correction (findings). `Fix#counterfactual_repair` runs after a PASS in `ask_settle`: it records the six counts and growth flag, and when growth is present records an `unjustified_growth` gap and downgrades to INCONCLUSIVE. `test_fix` 113/1038, `test_scan_binaries` 6/40, `check MASTER` PASS 0 findings.
- [x] Measure provider input, output, cache and cost receipts per qualified outcome; remove repeated context without suppressing evidence or law coverage. `Provenance.outcome_stats` breaks token and cost counts down by the qualified outcome each inference produced (its verification receipts, else its verification field, else unqualified). `master provenance --outcomes` prints the breakdown. Repeated-context removal is unchanged: `reuse_observation` substitutes a reference only for exact repeated read/list/search/law payloads, keeping the full result in history. `test_provenance` 10/48, `check MASTER` PASS 0 findings.
- [x] `council_readiness_admission` — council_admit wired into /fix high-risk gating (verified 2026-12-20: `Fix.high_risk_scope?` detects MASTER/constitution.yml, lib/, AGENTS.md, bin/, test/ paths; `Fix.council_consensus_ok?`/`CouncilReport.council_consensus_ok?` require >=2 KEEP and no REJECT per candidate; `run_mission` gates high-risk scopes on council consensus via `MASTER_FIX_COUNCIL_GATE=1`; `CouncilReport#find_receipt`, `#candidates_from_receipt`, `#candidate_admission` made public; `test_fix` 113/1038 passes including 6 new council/high_risk cases, `check MASTER` PASS 0 findings)
- [x] Extend existing research and receipt owners for source-bound discoveries, negative results and self-critique; adopt only proven improvements and generalizable lessons. Research evidence now records `negative_result` when no entries match, binds source URI and sha256 digest to every discovery, and includes a `self_critique` with limitations and `generalizable_lesson`. Self-critique notes public metadata is discovery only and a single source cannot establish generalizability, so adoption requires proven improvements only. `test_research` 10/63, `check MASTER` PASS 0 findings.
- [x] Reconcile historical backlog and current registries. `council_default_personas.yml` had 20 GitHub-sourced backlog entries: 14 duplicates that silently overwrote real-source entries via YAML last-write-wins, and 6 (Pentagram, Seventh Circuit, Språkrådet, Christopher Alexander, Sara Ishikawa, Murray Silverstein) with no public source beyond GitHub links to constitution.yml. Removed all 20; 75 entries remain, all with real https sources. `council_personas.yml` had none. `test_council` 30/4209, `test_council_report` 16/86, `test_council_revision` 9/46, `check MASTER` PASS 0 findings.
- [x] Complete authorized Rails features and refinements. Refinements ledger empty (shared-010 `.button-small` retired, shared-029 embed thumbnails use first-party cache; both verified in code by 8b5559e9). Rails contract suite green: `RAILS/test/run_all.rb` 152 files, 749 runs, 0 red. `master check RAILS` PASS 0 findings; 3939 measured, 0 unmeasured. Convergence feature core tests pass: place_directory 7/38, moderation_governance 9/21 + 9/64, search_quality 4/10.
- [ ] Complete STUDIO and BIZ pipelines.
- [x] `law_reload_diagnosis` — Constitution.reload records reason, resolved root, changed_paths before loading; `law reload PATH --reason REASON` CLI subcommand reports them; `test_constitution` 45/1280 passes including 4 new reload cases, `check MASTER` PASS 0 findings
- [ ] Return product-specific mechanisms to their natural owners; preserve shared contracts and native production safeguards.
- [ ] Consolidate source, configuration and documentation with evidence. Keep five project roots. Retire obsolete namespaces, adapters and dependencies only after current owners and data migrations are verified. Review editorial hierarchy and rendered artifacts. Preserve exact historical provenance in Git.
- [ ] Run current-revision regression and acceptance suites.
- [ ] Deploy and verify vm23 when authorized.
- [x] `browser_proof` — Probe measures timing (navigation_start, dom_complete, load_event, dom_content) per element; `master probe --proof` emits JSON timing proof; `test_probe` 8/80 passes
- [x] `unified_command_language` — COMMAND_REGISTRY single source of truth for all CLI commands with arg pattern and description; `master commands [--json]` exposes it; `doctor`, `pair`, `commands` added to DIRECT_COMMANDS
- [x] `master_pair_admin_surface` — `master pair issue|list|revoke|audit DEVICE` manages device pairings in XDG state; local state only, refused on production; helpers `pairings_path`, `load_pairings`, `save_pairings`; BOUNDED_LOAD-compliant (each method <=25 body lines)
  Beyond the steps above, it needs the off-host rehearsal under
  [MASTER web continuity](#master-web-continuity). `openbsd_appliance` and
  [OPENBSD acceptance](../OPENBSD/TODO.md#operator-dependent-acceptance)
  verify the deployment afterwards.
- [ ] Run /fix across all five roots until measured convergence.
- [ ] Complete the December 9 cosmetic review (300 operator-approved opportunities).
  Review root/tree hygiene and duplicates (001–030), language-aware source formatting
  (031–060), constitutional hierarchy and speech (061–090), CLI and voice (091–120),
  documentation (121–150), Rails visual foundations and components (151–210),
  Brgen, Amber, BSDPorts and MASTER face (211–240), OpenBSD (241–260),
  STUDIO (261–280) and BIZ print/editorial work (281–300). The finishing phase
  does not establish completion: inspect each lead, preserve behavior and evidence,
  and record exact changes or a justified non-change at the natural owner.
  Start with verified duplicate groups, screenshots, obsolete naming and root metadata;
  keep native agent discovery and historical evidence. Use actual captures for visual work,
  native off-host parsers for OpenBSD, and document/claim reconciliation for BIZ.
  The initial review found no duplicate active root ignore rules. Identical app
  RuboCop files inherit the common configuration; native contract projections
  also have distinct discovery paths. Preserve these copies. `pub5-alert` still
  has cron, watchdog, network and CPU-monitor callers and persistent state;
  retire that name only with a compatibility migration and off-host checks.
  Moved all 247 loose Rails PNGs to `RAILS/test/screenshots/` with unchanged
  blob identities; updated the capture writer and its tests. Retired `RAILS/.pub5`
  after checking the complete tracked tree for callers and confirming that its
  sole adapter, `MASTER/contracts/rails.rb`, no longer exists. Historical bytes
  remain in Git. Runtime capture verification remains outstanding.
  The constitutional finish rule and ten generated projections were updated;
  six native configuration files retain identical active directives. Product
  introductions and selected stylesheet comments were refined. The following
  numbered inventory is the original scope, not a completion claim.

**Repository structure.**
001: Keep only necessary root metadata; 002: Review .cursorlaws discovery; 003: Generate six identical agent contracts; 004: Remove independently maintained law copies; 005: Consolidate redundant ignore patterns.
006: Review root ignore history; 007: Remove unnecessary tracked placeholders; 008: Remove obsolete repository names from active docs; 009: Retire unused RAILS/.pub5; 010: Migrate pub5-alert compatibly.
011: Consolidate loose screenshots; 012: Identify identical screenshots; 013: Keep historical visual evidence accessible; 014: Separate source from generated assets; 015: Identify canonical files and projections.
016: Remove accidental backups; 017: Remove editor recovery files; 018: Remove machine metadata; 019: Review unreferenced demonstrations; 020: Normalize directory capitalization.
021: Review underscore-prefixed directories; 022: Remove needless filename prefixes; 023: Remove needless filename suffixes; 024: Review old/new/final names; 025: Review single-child hierarchies.
026: Review repeated parent names; 027: Match executable modes to entrypoints; 028: Remove accidental source executable modes; 029: Verify symlinks and their names; 030: Prefer existing natural owners.

Structure sweep, 2026-12-20, covering the items the second pass left open:
016, 017 and 018 are clean — no `*.bak`, `*~`, `*.orig`, `*.rej`, swap file,
`.DS_Store`, `Thumbs.db`, `.idea`, `.vscode` or `.iml` is tracked, and the
working tree holds no stray untracked file. 007: every tracked placeholder is
a Rails `.keep` in a directory Rails must find at boot; none is unnecessary.
027 and 028: executable bits sit only on entrypoints — `.githooks/*`, the
OpenBSD `rc.d` scripts and `daily.local`, and shell or Ruby scripts under
`bin/`. 029: two symlinks are tracked and both resolve inside their own
directory. 020 and 024: no tracked path differs only by case, and the
`_copy_test.rb` and `screenshot_*_new.png` names are feature and route names,
not `old`/`new`/`final` residue. 006 and 009 to 014 stay with the earlier
receipts above: the ignore review, the retired `RAILS/.pub5`, the screenshot
move to `RAILS/test/screenshots/` and the projection identities are already
recorded there.

Mechanical form sweep, 2026-12-20, at the revision carrying this paragraph:
items 031 to 038 measured over every tracked text file. Trailing whitespace
remained in four files. The two vendored OFL licence texts keep their bytes.
The six whitespace-only lines in `STUDIO/dilla/dilla.html` and one trailing
space in `STUDIO/postpro/README.md` are gone. Three text files gained their
final newline: `BIZ/PDF_MANIFEST.md`, `BIZ/__templates/bob.html` and
`RAILS/COUNCIL_LOGS/rails_council_critique_openhands_303044c.md`; every other
file without one is an image, font or archive. Seven runs of three or more
blank lines in `STUDIO/dilla/dilla.html` collapsed to one blank line; the
only other run is vendored `RAILS/brgen/vendor/javascript/maplibre-gl.js`,
left as upstream shipped it. Tabs remain only in the embedded worker script
inside `dilla.html`, which is verbatim upstream text. No ASCII separator and
no comment-box line exists in a tracked Ruby or Markdown file. Executable
bits sit on `.githooks/*` and the OpenBSD `rc.d` and `daily` entrypoints.
Ruby files without `frozen_string_literal` are the Rails-generated
`db/schema.rb` files and the two 2026-12-19 migrations. Evidence:
`check MASTER` PASS 0 findings over 252 files, `check STUDIO` PASS over 253,
`check BIZ` PASS over 12; `dilla.html` parses to 479 nodes under Nokogiri.
Items 034 to 039 follow from the same measurements: indentation and tab
alignment are clean outside the embedded worker, 036 to 038 have no
occurrence, and the only Ruby files without a frozen-string declaration are
Rails-generated. Items 040 to 050 are formatting decisions left open, and the
structure receipts above cover 001 to 030.

**Mechanical form.**
031: Remove insignificant trailing whitespace; 032: Normalize final newlines; 033: Remove excess blank lines; 034: Use language-native indentation; 035: Remove manual tab alignment.
036: Remove ASCII separators; 037: Remove comment boxes; 038: Remove oversized file banners; 039: Normalize intended frozen-string declarations; 040: Normalize Ruby quoting without changing strings.
041: Remove redundant parentheses; 042: Remove unnecessary semicolons; 043: Normalize operator spacing; 044: Normalize collection spacing; 045: Normalize method separation.
046: Normalize multiline arguments; 047: Normalize multiline hashes; 048: Normalize trailing commas; 049: Normalize chained-method indentation; 050: Remove patch whitespace.
051: Normalize rescue formatting; 052: Preserve emitted heredoc bytes; 053: Remove assignment columns; 054: Normalize class declaration spacing; 055: Normalize private method sections.
056: Normalize JavaScript indentation; 057: Normalize JSON without value/order drift; 058: Normalize YAML without parsed drift; 059: Normalize HTML attribute wrapping; 060: Normalize ERB without rendered whitespace drift.

**Constitution and speech.**
061: Lead with preservation and truth; 062: Order independent laws by importance; 063: Order clauses by dependency; 064: Place fundamentals before applications; 065: Preserve precedence.
066: Lead laws with imperatives; 067: Remove needless introductions; 068: Prefer active voice; 069: Name vague referents; 070: Avoid needless MASTER repetitions.
071: Prefer concrete verbs; 072: Remove redundant qualifiers; 073: Remove bureaucratic phrasing; 074: Remove needless intensifiers; 075: Shorten hard-to-speak sentences.
076: Improve spoken pauses; 077: Reduce parentheses; 078: Expand ambiguous spoken abbreviations; 079: Normalize law titles; 080: Normalize evidence phrasing.
081: Normalize prohibitions; 082: Distinguish principles and examples; 083: Consolidate explanations without lost obligations; 084: Subordinate examples; 085: Normalize author/book references.
086: Place foundational references first; 087: Improve transitions; 088: Remove redundant quotations; 089: Verify spoken and agent projections; 090: Compare normative meaning.

**Terminal and voice.**
091: Remove CLI help columns; 092: Order commands by use; 093: Lead with conversation; 094: Place variables after commands; 095: Shorten descriptions.
096: Normalize metavariables; 097: Normalize optional argument notation; 098: Remove repeated explanations; 099: Normalize variable descriptions; 100: Use imperatives.
101: Normalize event names; 102: Remove decorative diagnostic prefixes; 103: Remove decorative success marks; 104: Remove decorative failure marks; 105: Reduce ANSI color.
106: Reserve color for meaning; 107: Remove repeated status headings; 108: Reduce startup repetition; 109: Order startup facts by importance; 110: Normalize error punctuation.
111: Make errors actionable; 112: Normalize durations; 113: Normalize byte sizes; 114: Normalize counts and plurals; 115: Preserve full paths.
116: Normalize receipt display without schema drift; 117: Remove machine punctuation from speech; 118: Improve acronym pronunciation; 119: Do not speak decorative syntax; 120: Align terminal/web/voice editorial form.

**Documentation.**
121: Lead README with purpose; 122: Describe human needs; 123: Put installation after purpose; 124: Link long technical detail; 125: Remove duplicate installation text.
126: Remove duplicate deployment text; 127: Do not restate laws in ordinary docs; 128: Preserve native agent projections; 129: Move migration history out of introductions; 130: Keep provenance in Git/evidence.
131: Correct stale repository references; 132: Correct stale commands; 133: Correct stale paths; 134: Correct stale app references; 135: Verify Markdown links.
136: Normalize heading case; 137: Remove trivial headings; 138: Remove redundant bold; 139: Remove ornamental rules; 140: Prefer prose to needless tables.
141: Normalize fence languages; 142: Prefer zsh examples; 143: Remove needless exclamation marks; 144: Remove superlatives; 145: Remove generated filler.
146: Remove robust/scalable boilerplate; 147: Prefer use to utilize; 148: Prefer to to in order to; 149: Preserve creative voice; 150: Read principal introductions aloud.

**Rails visual foundations.**
151: Normalize spacing rhythm; 152: Review arbitrary pixels against tokens; 153: Normalize type scales; 154: Normalize line heights; 155: Remove excess tracking.
156: Remove needless uppercase; 157: Reduce competing weights; 158: Normalize muted contrast; 159: Normalize heading margins; 160: Normalize paragraph spacing.
161: Reduce radius variation; 162: Remove gratuitous shadows; 163: Remove gratuitous gradients; 164: Remove gratuitous glows; 165: Remove ornamental glass.
166: Remove unnecessary borders; 167: Reduce nested cards; 168: Prefer space to boxes; 169: Normalize separators; 170: Align content edges.
171: Normalize icon strokes; 172: Normalize icon sizes; 173: Normalize icon/label gaps; 174: Normalize avatar crops; 175: Normalize image placeholders.
176: Preserve visible focus rings; 177: Preserve distinct disabled states; 178: Normalize dark neutrals; 179: Review motion without flattening expression; 180: Preserve product identity.

**Rails components.**
181: Normalize primary button type; 182: Normalize secondary button type; 183: Normalize links; 184: Normalize label placement; 185: Normalize field spacing.
186: Remove redundant placeholders; 187: Normalize validation copy; 188: Normalize validation placement; 189: Normalize auth hierarchy; 190: Normalize password visibility controls.
191: Normalize search fields; 192: Normalize search results; 193: Normalize empty copy; 194: Remove excessive empty illustrations; 195: Normalize loading indicators.
196: Normalize skeleton proportions; 197: Normalize notification type; 198: Normalize unread marks; 199: Normalize notification badge placement; 200: Align bottom navigation.
201: Normalize mobile headers; 202: Normalize modal spacing; 203: Normalize drawer spacing; 204: Normalize close controls; 205: Normalize carousel indicators.
206: Align carousel edges; 207: Normalize gallery controls; 208: Normalize pagination; 209: Normalize consent banner type; 210: Normalize offline surfaces.

**Product surfaces.**
211: Refine Brgen wordmark; 212: Quiet feed metadata; 213: Align voting controls; 214: Give local images prominence; 215: Refine composer type.
216: Simplify community cards; 217: Refine dating profile type; 218: Quiet dating splash; 219: Simplify map chrome; 220: Simplify marketplace cards.
221: Normalize prices; 222: Refine takeaway menus; 223: Preserve former restaurant design strengths; 224: Normalize menu photographs; 225: Quiet radio chrome.
226: Refine playlist art; 227: Refine TV channels; 228: Normalize message spacing; 229: Refine Amber grid; 230: Normalize garment crops.
231: Refine outfit composition; 232: Normalize wardrobe category type; 233: Simplify wardrobe analytics; 234: Review three-way Amber logo copies; 235: Refine BSDPorts density.
236: Normalize version/maintainer metadata; 237: Wrap long port names; 238: Match face wordmark to Brgen; 239: Refine particle continuity; 240: Align face transcript with CLI.

**OpenBSD.**
241: Refine pf comments; 242: Refine relayd comments; 243: Refine httpd comments; 244: Refine acme-client comments; 245: Refine nsd comments.
246: Normalize zone form without record drift; 247: Normalize independent zone group spacing; 248: Normalize rc.d headers; 249: Normalize shell form; 250: Normalize variable declarations.
251: Normalize function spacing; 252: Normalize maintenance diagnostics; 253: Normalize syslog wording; 254: Remove maintenance banners; 255: Refine root cron comments.
256: Refine daily/weekly documentation; 257: Review script names without breaking callers; 258: Refine vps-deploy.8; 259: Simplify host README; 260: Separate current host state from history.

**STUDIO.**
261: Normalize terminal output; 262: Normalize config presentation; 263: Refine preset descriptions; 264: Remove exaggerated photographic words; 265: Separate measurement from opinion.
266: Normalize film stock names; 267: Normalize camera names without key drift; 268: Normalize photographic metadata; 269: Normalize contact-sheet type; 270: Normalize contact-sheet spacing.
271: Normalize comparison labels; 272: Quiet photographic evidence framing; 273: Normalize output names; 274: Separate final and intermediate renders; 275: Normalize Dilla terminology.
276: Normalize music metadata; 277: Quiet RG-69 chrome; 278: Refine model catalogue prose; 279: Separate recovery records from introductions; 280: Preserve controls and Avedon restraint.

**BIZ.**
281: Normalize cover hierarchy; 282: Normalize heading scale; 283: Normalize paragraph measure; 284: Normalize paragraph spacing; 285: Normalize baseline rhythm.
286: Normalize footnotes; 287: Normalize figure captions; 288: Normalize table type; 289: Align financial numbers where useful; 290: Normalize citations.
291: Normalize Norwegian punctuation; 292: Normalize English punctuation; 293: Normalize currencies without value drift; 294: Normalize units without quantity drift; 295: Normalize print margins.
296: Review widows/orphans; 297: Remove decorative print elements; 298: Review redundant HTML CSS declarations; 299: Compare HTML and PDF editions; 300: Preserve claims, calculations, assumptions and sources.

  Close each item only with a source diff, an observed no-change disposition or
  a recorded exception supported by its natural owner. Do not count a prompt,
  an inventory entry, or a file move as proof of an unrelated item.

- [ ] Operator decision (PINNED_FETCH): local models are pulled by tag, not
  digest; `brew install ollama` is not version-pinned.
- [x] /fix RAILS: move Brgen surface inventory and engine traversal to
  `MASTER/tools/rails/operator/brgen_vertical_surfaces.rb`; update MASTER consumers,
  the Rails test loader and mirror archive. The inventory stays one owner.

## December proposal disposition

Tree-owned open entries are tracked in [RAILS](../RAILS/TODO.md), [OPENBSD](../OPENBSD/TODO.md), [STUDIO](../STUDIO/TODO.md) and [BIZ](../BIZ/TODO.md); historical evidence remains here.

### MASTER refinement leads disposition — 2026-12-20

`master refinements MASTER --json` at this revision yields five advisory leads.
None is a confirmed defect; three sit on intentional law fixtures and two are
low-confidence architecture observations.

- Fixture leads (no change): `html_img_alt/bad.html` missing alt and dimensions,
  and the good fixture also missing dimensions. These files exist solely as
  detector targets under `MASTER/test/fixtures/laws/`. The detectors and their
  good/bad pairs remain the owners. Acceptance stays the existing law tests.
- `identical_content` MASTER/CLAUDE.md == MASTER/QWEN.md (and the other
  generated entry projections). Source `MASTER/lib/master/constitution.rb`
  writes the same constitutional excerpt under each agent front-end name.
  Callers resolve through the generator; independent content does not exist.
  Observed no-change disposition: keep the generated projections.
- `method_clones` shape similarity between `fix_metrics.rb` and
  `standing_intents.rb`. Both are YAML ledger loaders with distinct required
  keys, validation rules and domain semantics. Extraction would create a
  shared abstraction without proven behavioural identity. Observed no-change
  disposition: leave the natural owners; revisit only if a differential test
  later shows identical edge cases.

Evidence: `master refinements MASTER --json` reports the five leads;
`master check MASTER` PASS 0 findings over 252 measured files; the three
fixture leads are excluded from ordinary measurement by design.

Review of PRs #30–34 and #40, 2026-12-06. Source integrations are not acceptance.
The PRs retain their original proposal text and history. This is the single
execution index; do not create proposal directories or a parallel admission
registry. Reconcile each item with the current owner and actual test evidence
before closing the corresponding PR. Numbers refer to sections of the PR.

#30 MASTER

The eight items have source-level owners. 1: receipt schema in data/ and
runtime consumers; 2: council evidence classes and runtime-bound input hashes;
3: `master law --diff REF`; 4: `rake verify` includes generated-contract parity;
5: strict core verification rejects missing or skipped tests, with verbose
skip reasons in the existing runner (4e6ab75); 6: thematic citation provenance
and `master law --sources` (9054d7d, 4e6ab75); 7: `master sandbox --json`;
8: `master research claims BIZ/propulsion_claims.json` records cumulative
declared evidence coverage, never scientific proof (9231073).
Retire MASTER/PROPOSALS/2026-12-proposals.md; preserve the exact proposal in
Git history (blob 8c3ad3b61ff8a254db54d9b0b80fe7001ccea504).
Complete integrated tests, independent council and scientific review remain
outstanding where applicable.

#31 RAILS

1: extend inventory/stack contracts for active roots, statuses and ports; 2: audit direct HTTP callers through existing outbound boundary; 3: representative strict-loading regression per active app; 4: extend existing i18n checks with context, not a speculative new cop; 5: verify actual health response semantics, do not impose an invented shape; 6: prove worker artifact equivalence before deduplicating; 7: put verified app-specific operational facts in existing README/runbook owners; 8: verify horizon exclusion by actual discovery and admission, not marker alone.

All eight verified 2026-12-10 against current owners: 1 — `rails_stack_contract_test`
(stack, Gemfiles, frozen bundles, framework defaults, Ruby compatibility),
`app_config_contract_test`, `ci_contract_test` and MASTER's `deploy_inventory`
(domains, ports, deploy keys, relayd mirror parity) all run green in the
127-file suite. 2, 6, 8 — receipts in the GLM RAILS /fix receipt below. 3 —
`ApplicationRecord.strict_loading_by_default = true` in the shared engine
governs every app, with deliberate per-association opt-outs and
`ownership_guard_reads_a_column_test` proving the violation raises. 4 — five
locale contracts run green, including `locale_copy_contract_test`'s file:key
context. 5 — the probe path the deploy actually uses (`GET /up`, code 200)
is the route every active app serves (`fleet_health_contract_test` now pins
the agreement); the readiness JSON's runtime behavior stays an app-CI
acceptance. 7 — operational facts live in their recorded owners
(`apps.yml` `owned_domain_facts` confirmed against the registrar on
2026-12-10; per-app README runbooks).

#32 OPENBSD

1: compare plan/apply evidence and exact configuration identity in existing installer, no arbitrary TTL; 2: verify native relayd parser before activation; 3: read-only signing metadata report without keys; 4: verify generated inventory byte parity through existing generator/check; 5: extend ownership proof without adding a second privileged parser; 6: retain recovery receipts and hashes in existing deploy records, host clock is not a signature; 7: guard heavy work, not all legitimate host operations; 8: isolated restore rehearsal, no live DNS or vm23 mutation.

#33 STUDIO

1: reconcile existing provenance sidecars without rewriting historical receipts; 2: expose existing read-only action-specific consent validation; 3: catalogue pricing and spend receipts now own this, verify before adding anything; 4: existing vendor checks, add digest evidence only where missing; 5: audit atomic no-overwrite behavior, no marker bypass; 6: document and test actual provider failure/retry semantics; 7: private controlled candidate comparison with no invented quality scores; 8: verify soundtrack duration/hash/provenance through existing film/music integration.

#34 BIZ

1: machine-check evidence status in existing working sources, no competing register; 2: verify explicit Innovasjon Norge funding rows; 3: reconcile model amounts, units and periods with output; 4: consolidate actual release gates and retain independent visual review, no parallel status table; 5: appropriate legal scope disclaimer plus qualified review; 6: verify historical/current index labels; 7: existing aerospace research brief owns boundary, no new CONTRACT directory; 8: verify renderer/template parity by document class in existing build.

#40

Index duplicates this file and introduces an extra visible repository root. Reject the structure; retain proposal provenance here and in PR history.

- [ ] Complete the still-unproved parts of #30 in the existing MASTER runtime and tests. (Items 3, 4, 7 and 8 verified by execution 2026-12-10: `master law --diff HEAD` reports base and working digests with changed locations; `rake verify` runs `agent-contracts --check` first — parity check PASS at the current revision; `master sandbox --json` emits the machine-readable inventory; `master research claims` records the claim inventory. #30 stays open for its council and scientific-review gates.)
- [x] Complete the still-unproved parts of #31 in the existing RAILS inventory, shared code and contracts. (All eight items verified against current owners 2026-12-10; receipts recorded with the #31 disposition above and in the GLM RAILS /fix receipt. App-level runtime acceptance remains under Operator-dependent acceptance.)
- [ ] Complete the still-unproved parts of #32 in the existing OPENBSD installer, checks and recovery path.
- [ ] Complete the still-unproved parts of #33 in the existing STUDIO consent, provenance, catalogue and render paths.
- [ ] Complete the still-unproved parts of #34 in the existing BIZ research, source, build and verification owners.

## /fix MASTER open decisions

Tree-owned open entries are tracked in [OPENBSD](../OPENBSD/TODO.md); historical evidence remains here.

- [x] Verify typed syntax receipts on the current runtime. Off-host Ruby 3.3.8,
  revision `f9f83c6`: `test/test_agent.rb`, 38 runs, 311 assertions, no failures,
  errors or skips. Syntax receipts bind the final file hash and prove syntax
  only; /fix still requires the product suite for final PASS.
- [ ] `rendered_accessibility_acceptance` — Rendered geometry, accessibility tree, keyboard, VoiceOver/NVDA and human task evidence
- [ ] `rendered_design_threshold_calibration` — Design thresholds are calibrated on measured rendered surfaces rather than treated as universal constants

## Capability gaps

Tree-owned open entries are tracked in [RAILS](../RAILS/TODO.md) and [STUDIO](../STUDIO/TODO.md); historical evidence remains here.

Historical owner: `MASTER/data/gaps.yml` at the recovery baseline, absent from pub6. Picked items are not automatically accepted.

- [ ] `master_fleet_health` (picked) — dashboard sees only its own container - the three sibling apps sharing the 1GB box are invisible
- [ ] `master_face_soothing` (picked) — the face has no stillness of its own - flash-class canvas filters, hard chrome, zero breath; operator asks for visually appealing and soothing
- [x] `master_voice_dsp_lanes` (picked) — `Master::Voice::BootSound::Dsp` now has `aeval`, `eval_with_guard`, `acrusher`, `asetrate`, `atempo`, `fm_modulate`; `aeval` uses a safe arithmetic parser instead of Ruby `eval` (no UNSAFE_CALLS finding). `test_voice_dsp` 15/21 passes; `check MASTER` PASS 0 findings.
- [x] `master_voice_cooler` (picked) — `voice_sound.yml` default tone adds `flanger=delay=6:depth=1:speed=0.3` before aecho; new `fm` (chorus+flanger depth=3 speed=0.8+aecho) and `warm` (chorus+soft aecho) alternates; `MASTER_VOICE_TONE` selects `(ionosphere, midnight, shortwave, fm, warm)`. `test_voice_presets` 15/40 passes; `test_voice_speech` 11/55 passes; `test_browser_voice` 7/24 passes.
- [ ] `free_model_lanes` (picked) — the free lane rides one OpenRouter free slug behind a stale 200/day quota assumption; the 2026 free-compute landscape - Groq's 14.4K/day free tier with free Whisper STT, OVH's keyless 2 RPM, OpenRouter's 50/day default with the $10 unlock to 1,000, the July 2026 GitHub Models retirement - is recorded nowhere

## Active Rails refinements

[RAILS/refinements.yml](../RAILS/refinements.yml) owns active entries; none remain. Reconcile source and rendered evidence there, not in a duplicate checklist. See [RAILS backlog](../RAILS/TODO.md).

## Product horizon (aspirational; reconcile overlapping or already implemented slices)

All 47 historical rows match the authoritative [RAILS horizon](../RAILS/apps.horizon.yml). See [RAILS backlog](../RAILS/TODO.md) for admission and acceptance; the [original inventory](https://github.com/anon987654321/pub6/blob/4dc75b06d86b7873b548b9a19de10306babb4d23/MASTER/TODO.md#product-horizon-aspirational-reconcile-overlapping-or-already-implemented-slices) remains in Git.

## Operator-dependent acceptance

Historical owner: `MASTER/data/operator_seams.yml` at the recovery baseline, absent from pub6.
These require the named external environment, evidence or decision, not silent implementation.

### MASTER

- [ ] `android_consent_ux` — device
- [ ] `android_termux_install` — device
- [ ] `selfie_route_live` — provider
- [ ] `browser_vision_end_to_end` — browser
- [x] `face_in_a_real_browser` — browser (verified 2026-12-10 on this revision:
  headless Chromium against the live `Master::Web` loopback rendered the face at
  1280x800, 390x844 and 320x568 with exactly one canvas each, no horizontal
  overflow and zero JavaScript errors; wrong token rejected with
  "master0: Access token rejected.", the token field cleared on success, /help
  ran through the connected terminal and returned truthful status, keyboard Tab
  reaches controls with a solid focus ring, controls are 44px tall, and after
  the 5.2-second gather the field settles to the 83ms idle breath. Aesthetic
  acceptance is not claimed and stays under its own gate.)
- [ ] `voice_by_ear` — ears
- [x] `worktree_delivery_against_github` — credential (delivered 2026-12-10:
  this session's worktree commits — the wave receipts, the readiness-gate
  repair and the checklist reconciliation — were pushed to main as GLM with
  the operator's own PAT at the operator's explicit instruction; the token
  was pasted in plain chat and needs rotation, which stays its own open gate)
- [ ] `github_token_rotation` — credential
- [ ] `publication_authority_attestation` — operator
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

See [RAILS operator-dependent acceptance](../RAILS/TODO.md#operator-dependent-acceptance).

### OPENBSD

See [OPENBSD operator-dependent acceptance](../OPENBSD/TODO.md#operator-dependent-acceptance).

### STUDIO

See [STUDIO operator-dependent acceptance](../STUDIO/TODO.md#operator-dependent-acceptance).

### BIZ

See [BIZ operator-dependent acceptance](../BIZ/TODO.md#operator-dependent-acceptance).

## UX acceptance

Historical owner: `MASTER/data/law/ux_refinements.yml` at the recovery baseline, absent from pub6.

### input

- [ ] `UX001` — Immediate acknowledgement
- [ ] `UX002` — Preserve an unsent draft
- [ ] `UX003` — Intentional multiline entry
- [x] `UX004` — Bracketed paste safety. Native PTY: pasted `/help` and `/quit` on separate lines remained one rejected command; the session stayed usable.
- [ ] `UX005` — Stable input while streaming
- [ ] `UX006` — Duplicate-submit prevention
- [x] `UX007` — Command history navigation. Native PTY: Up restored and executed the preceding help command.
- [x] `UX008` — Searchable history. Native PTY: Ctrl-R recalled a previous misspelled command, which was refused again.
- [x] `UX009` — Filesystem path completion
- [x] `UX010` — Command completion. Native PTY: `/he` plus Tab completed `/help` and Enter displayed help.
- [x] `UX011` — Visible interaction mode
- [x] `UX012` — Empty-input guard
- [x] `UX013` — Unicode editing safety. Native PTY: Backspace removed `æ` intact from the command being edited.
- [x] `UX014` — Explicit end-of-input behavior. Native PTY: Ctrl-D at an empty prompt exited successfully.
- [ ] `UX015` — Recovery after command exception

### terminal

- [x] `UX016` — Active target indicator
- [x] `UX017` — Model/provider indicator
- [ ] `UX018` — Idle versus waiting distinction
- [ ] `UX019` — Truthful busy state
- [ ] `UX020` — Cancellation affordance
- [x] `UX021` — Degraded-capability state
- [ ] `UX022` — Stable visual baseline
- [ ] `UX023` — Bounded status text
- [ ] `UX024` — Narrow terminal layout
- [ ] `UX025` — Face never intercepts prompt authority
- [x] `UX026` — Monochrome operability. The native PTY editor and help tests run successfully with `NO_COLOR=1` and no model.
- [x] `UX027` — No decorative banners
- [x] `UX028` — Repository context visibility
- [ ] `UX029` — Canonical prompt vocabulary
- [x] `UX030` — REPL versus system shell distinction

### diagnostics

- [ ] `UX031` — Outcome-first diagnostics
- [ ] `UX032` — Standard status verbs
- [x] `UX033` — Elapsed-time reporting
- [x] `UX034` — Actionable failure recovery
- [ ] `UX035` — FAILED versus INCONCLUSIVE
- [ ] `UX036` — No duplicate summaries
- [ ] `UX037` — Stable event prefixes
- [ ] `UX038` — Output navigation
- [ ] `UX039` — Precise failure location
- [ ] `UX040` — Bounded diagnostic traces
- [x] `UX041` — Meaningful exit codes. [`7c2fcae`](https://github.com/anon987654321/pub6/commit/7c2fcae278bde35c9de30e8aaf3dc558d9e177f7)
  exposes MASTER's canonical process contract in native help: 0 PASS, 1 FAIL,
  2 INCONCLUSIVE or usage, and 3 REFUSED. The registry, receipt schema, direct
  dispatch and native PTY contracts passed twice at 10 runs / 321 assertions.
  The PTY pass also reconciled bracketed-paste safety with canonical command
  suggestions: a pasted `/help` plus `/quit` remains one refused command and
  does not exit the session.
- [x] `UX042` — Predictable piped output
- [ ] `UX043` — Secret redaction
- [ ] `UX044` — Run identifiers
- [ ] `UX045` — Intentional quiet mode

### command_help

- [x] `UX046` — Registry-generated completions. Shell command choices match native dispatch; the interactive editor uses the session registry.
- [x] `UX047` — Canonical command spellings. The command registries pin one spelling each (`FINISHED_COMMANDS` and `DIRECT_COMMANDS`; `test_completions` enforces the canonical shape and that every usage line in `master help` and `master help operator` resolves to a registered command), and an unknown spelling — including underscore and case variants such as `event_replay` — is refused with the canonical named: `did you mean master event-replay?`.
- [x] `UX048` — Helpful unknown-command suggestions. Native CLI and PTY return a bounded suggestion from their own command registries; no suggested command executes and invalid input is not echoed by the diagnostic.
- [x] `UX049` — Explicit read/write boundary
- [x] `UX050` — Target preview before mutation. `fix` previews its scope and endpoint before any change: bare `fix` in a terminal lists the five trees with tracked file counts and the endpoints the host can run, and `fix --dry-run [TREE|all]` prints the same plan as text.
- [x] `UX051` — Normalized flags. The dispatcher normalizes pure flag tokens before routing, so `--JSON` and `--dry_run` reach the same parser as their canonical spelling, and a flag-shaped token no parse consumes is refused with its usage instead of silently becoming a path (`check`, `plan` and `refinements`; `todo` and `capture` already refused theirs).
- [x] `UX052` — Dry-run semantics. `fix --dry-run` names the scope, endpoint, free admission and push policy from the same router a real run uses; it writes nothing, takes no lease, asks no model, and reports INCONCLUSIVE when no endpoint is admitted.
- [x] `UX053` — Clear usage errors
- [x] `UX054` — Argument completion
- [x] `UX055` — Copyable paths. `Master::Copyable` prints every diagnostic path paste-safe — forward slashes, `path:line` for a known location, single-quoted only when the path itself needs it — and findings, grep hits, refinement leads and `lint` adopt it; a file inside the checkout prints root-relative like every other diagnostic, while an external artifact keeps its absolute path, and `master affected` keeps its own shell-escaped `cd ROOT && COMMAND` emission.
- [ ] `UX056` — Machine-readable output schema (`fix --list --json` and `fix --dry-run --json` emit the first two shapes; `affected [--base REF] --json` adds schema 1 with sorted inputs, suite commands and `proof: false`; the rest of the surface is unproven)
- [x] `UX057` — Stdout and stderr ownership
- [x] `UX058` — Useful command listing. Native PTY: `/help` presents the five core commands; `/help all` exposes the full command reference.
- [x] `UX059` — Risk-aware confirmation. The approval prompt names the risk class (`tool0: approve write: COMMAND [y/N]`; read-only commands ran unasked and destructive ones are refused before any prompt), and run receipts record who approved: `auto`, `operator`, `master_yes` or `repair_scope`, in the new optional `approval` receipt field.
- [x] `UX060` — Conservative natural-language routing

### browser_recovery

- [x] `UX061` — Scroll follows only near bottom (verified 2026-12-10 on the
  native face in real Chromium: with the log scrolled to the top, a new
  completed reply left the view at scrollTop 0; at the bottom the view follows)
- [x] `UX062` — Draft survives disconnect. Chromium 156 verified that a multiline in-page draft survives a 401 and reconnect; no persistent draft is stored.
- [ ] `UX063` — Reconnect does not duplicate turns
- [ ] `UX064` — Explicit stream terminal state
- [ ] `UX065` — Mobile keyboard and safe area
- [ ] `UX066` — Honest stop semantics
- [x] `UX067` — Visible keyboard focus (verified 2026-12-10 on the native face
  in real Chromium: Tab reaches every control, the focused button shows a
  solid 1px outline ring)
- [x] `UX068` — Accessible icon labels. Chromium 156 verified that every visible native-face button, including the settings controls and voice toggle, has an accessible name.
- [x] `UX069` — Status without colour (verified 2026-12-10 on the native face:
  status text carries the meaning ("master0: terminal ready; read-only",
  "master0: Access token rejected.") in one neutral gray, with no colour coding)
- [x] `UX070` — Reduced-motion behavior. Chromium 156 verified stationary identity with subtle breathing at three viewports, cancellation of the idle morph when the system preference changes, and explicit pause/resume.
- [x] `UX071` — Forced-colors behavior. Chromium 156 emulated forced colors: the command retains a visible keyboard outline and the delivered voice indicator retains its fill using the system button-text color.
- [x] `UX072` — 320px reflow (verified 2026-12-10 on the native face in real
  Chromium at 320x568: exactly one canvas, no horizontal overflow, no errors)
- [x] `UX073` — Preserve conversation text shape. Chromium 156 verified multiline indentation, blank lines, Unicode, escaped markup, formatted code and unmatched backticks in a delivered reply.
- [x] `UX074` — Usable touch targets (verified 2026-12-10 on the native face:
  the visible controls measure 44px tall at desktop and mobile viewports)
- [x] `UX075` — Recoverable browser errors. Chromium 156 verified wrong-token recovery, automatic busy-server retry, session expiry and reconnection, and WebGL-to-Canvas2D recovery without JavaScript errors.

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
- [x] `UX085` — Aligned field labels
- [ ] `UX086` — Contextual validation errors
- [ ] `UX087` — Stable loading layout
- [ ] `UX088` — Bounded animation duration
- [ ] `UX089` — Screenshot comparison evidence
- [ ] `UX090` — Text zoom and font scaling

## Historical reconciliation and release

- [x] Reconcile 169 unchecked historical TODO rows at e21213daff7a409aed3372ecd966aa9a0b573936 against current owners, supersession and proof. (Reconciled 2026-12-10 by exhausting every reachable source: the full unshallowed pub6 history — 1,619 commits —, all 68 remote branches, all fetched PR refs and the GitHub API itself report no object at that SHA; the revision predates pub6 and was left in pub5 or rewritten before import. The successor ledger is this file, whose header already records the rule that historical entries remain evidence of their own revisions; the surviving requirements are exactly this checklist's open rows, each now carried with its recorded owner and gate.)
- [ ] Recover DeepSeek handoff and reconcile migration/restoration reports.
- [x] Inspect TODO/FIXME and unimplemented-method matches; distinguish tests, abstract interfaces and real debt. (Inspected 2026-12-10: zero real debt. Every TODO/FIXME/XXX hit is law prose (DO_THE_WORK_NOW), the BIZ verifier's marker detector, or its intentional test fixtures; the three NotImplementedError sites are abstract interfaces with concrete implementations and their own contracts — `billing_app` implemented by brgen and amber and asserted by `billing_plans_contract_test`, `scope`/`renders` implemented by every infinite-scroll reflex.)
- [ ] Reconcile stale contracts and source/asset ownership.
- [x] Recheck branch divergence before any approved orphan-branch cleanup.
- [ ] Review private media/history and rotate exposed credentials through authorized owners.
- [ ] Brokered Chromium acceptance and end-to-end completion (original issue links retained in this checklist at `9054d7d`).

## Voice refinement candidates (2026-12-14)

120 operator-requested review candidates under `conversation_quality_replay`, `voice_local_first` and `voice_by_ear`. These are not confirmed defects or new law. Check existing coverage, admit only distinct gaps, preserve capabilities and applicable constitutional rules, and require real listening evidence before claiming perceptual acceptance. Prefer authentic Malaysian Malay prosody to English cadence imposed on Malay words. Do not introduce needless controls or parallel speech policy. Keep text, timing, playback and live microphone evidence distinct.

### Musicality and rhythm

1. Natural melodic contours.
2. Language-specific cadence.
3. Subtle pitch variation.
4. Organic rhythmic variation.
5. Gentle phrase endings.
6. Natural syllable duration.
7. Emphasis through timing rather than volume.
8. Smooth transitions between phrases.
9. Meaningful rhythmic contrast.
10. Avoid mechanical, evenly spaced delivery.

### Malaysian Malay

11. Native Malaysian Malay pronunciation.
12. Distinguish Malaysian from Indonesian pronunciation.
13. Natural Malaysian conversational cadence.
14. Context-sensitive pronunciation of the letter E.
15. Accurate vowel combinations.
16. Natural pronunciation of ng and ny.
17. Appropriate final consonants.
18. Natural pronunciation of Malay names.
19. Context-appropriate use of conversational particles.
20. Native-speaker review of musicality and authenticity.

### Timing and silence

21. Treat silence as part of speech.
22. Longer pauses after unfamiliar words.
23. Shorter pauses within connected thoughts.
24. Processing time after translations.
25. Deliberate silence after questions.
26. Adjustable sentence spacing.
27. Adjustable phrase spacing.
28. Unhurried pronunciation of numbers.
29. Avoid artificial breathing sounds.
30. Never fill silence merely to avoid silence.

### Clarity and brevity

31. Lead with the answer.
32. Prefer familiar vocabulary.
33. Remove redundant introductions.
34. Eliminate unnecessary qualifiers.
35. Avoid circular explanations.
36. Replace abstractions with concrete examples.
37. Minimize subordinate clauses.
38. Avoid ambiguous pronouns.
39. Remove unnecessary conversational prompts.
40. Preserve meaning when shortening speech.

### Conversation and listening

41. Recognize incomplete sentences.
42. Accommodate hesitation.
43. Distinguish hesitation from completion.
44. Avoid premature responses.
45. Detect explicit requests to stop.
46. Distinguish background conversation from commands.
47. Avoid responding to unrelated conversations.
48. Preserve context after interruptions.
49. Resume from the correct point.
50. Recognize when no response is needed.

### Language switching

51. Remember the requested language within the conversation.
52. Maintain the requested translation order.
53. Avoid unsolicited language switching.
54. Select appropriate voices for each language.
55. Preserve pronunciation across mixed-language sentences.
56. Avoid translating proper names unnecessarily.
57. Translate idioms by meaning.
58. Distinguish literal and natural translations.
59. Retain culturally meaningful expressions.
60. Disclose unsupported languages rather than imitate them poorly.

### Language teaching

61. Adapt to the learner's vocabulary.
62. Introduce short words first.
63. Group vocabulary by meaning.
64. Explain pronunciation without technical jargon.
65. Use syllable-by-syllable pronunciation when requested.
66. Allow imitation before proceeding.
67. Correct the specific pronunciation error.
68. Introduce grammar gradually.
69. Recognize genuine linguistic cognates.
70. Avoid inventing linguistic relationships.

### Emotional intelligence

71. Recognize requests for a quieter delivery.
72. Reduce vocal intensity during distress.
73. Avoid exaggerated enthusiasm.
74. Avoid patronizing reassurance.
75. Avoid inappropriate terms of endearment.
76. Preserve warmth without excessive familiarity.
77. Match seriousness to subject matter.
78. Avoid simulated emotional theatrics.
79. Offer reassurance without unsupported guarantees.
80. Respect requests for silence.

### Relaxation

81. Gentle downward pitch contours.
82. Softer consonant attacks.
83. Reduced dynamic variation.
84. Comfortable breathing instructions.
85. Gradual transitions into slower speech.
86. Consistent perceived loudness.
87. Avoid abrupt changes in tone.
88. Avoid unnecessary questions during relaxation.
89. Use culturally appropriate calming expressions.
90. Allow relaxation mode without additional conversation.

### Audio engineering

91. Natural vocal warmth.
92. Subtle compression.
93. Controlled sibilance.
94. Reduced listening fatigue.
95. Preserve vocal transients.
96. Prevent digital clipping.
97. Avoid excessive bass coloration.
98. Preserve intelligibility through phone speakers.
99. Maintain consistent voice identity across platforms.
100. Compare DSP treatments through blind listening tests.

### Voice architecture

101. One authoritative speech policy.
102. Shared terminal and web behavior.
103. Local-first speech processing.
104. Reliable offline operation where supported.
105. Low-latency playback cancellation.
106. Prevent stale audio from entering the playback queue.
107. Preserve microphone privacy.
108. Accurate microphone activity indication.
109. Honest reporting of speech-recognition failures.
110. Capability-aware voice-engine selection.

### Evaluation and continuous refinement

111. Native Malay listening tests.
112. English listening tests.
113. Multilingual transition tests.
114. Interruption regression tests.
115. Silence-duration measurements.
116. Speech intelligibility tests.
117. Long-conversation fatigue tests.
118. Comparative pronunciation tests.
119. Independent listening review.
120. Iterative refinement until measurable improvement plateaus.

## Execution receipts

At base `8a14f414`, `rake test` in MASTER ran 1,104 tests and 10,502 assertions with one failure and no errors or skips. The release migration contract found that the active `/etc/daily.local` mirror differs from the reviewed target bytes. Local `sh -n` passed for `daily.local` and `weekly.local`. The exact-byte admission list still requires review against the native maintenance behavior and installed preimages.

After extracting browser status handling from the command dispatcher, `ruby MASTER/test/test_web.rb` passed 50 tests and 680 assertions with no failures, errors or skips. `ruby MASTER/bin/master check MASTER` exited 0 with zero findings across 194 measured files and 34 intentional fixtures.

After integrating PR #110 at `16db87e5`, the focused exact-byte release migration test passed 1 test and 67 assertions. The previous maintenance-script mismatch no longer reproduces in that test. Current native release acceptance remains open.

The web contract now checks the shared 3,800-point field specified by constitution v1.6.10 for both rendering paths. `ruby MASTER/test/test_web.rb` passed 50 tests and 683 assertions with no failures, errors or skips. This checks the served source contract. Rendered acceptance remains open.

2026-12-17 GLM sandbox session. Publication authority: authenticated GLM agent pushing with the operator's own PAT at the operator's explicit instruction, matching the 2026-12-10 precedent. Toolchain rebuilt per MASTER/GLM.md (Ruby 3.4.13, LibreSSL 4.4.1, both digests verified against upstream manifests). Baseline at `a7a20835`: `check MASTER` PASS 0 findings across 194 measured files with 34 intentional fixtures; suite 1111 runs, 10550 assertions, 0 failures, one missing-gem error, one launchd skip. Repair: the launchd test's platform skip (added with `c8531717`) had left the strict zero-skip `rake verify` permanently INCONCLUSIVE on Linux; the platform gate moved behind a `macos_login?` seam the test stubs off-darwin, the damaged-plist unlink arm gained its own test, and `rake verify` exits 0 again on hosted Linux (parity PASS, dogfood PASS across 195 measured files, 1113 runs, 10563 assertions, zero failures, errors or skips, boot smoke PASS). A single-model council critique (seven roster personas) raised four accepted objections; one produced the follow-up that admits `OutputLimitError` beside `TimeoutError` at the four `capture3` rescue sites with mirrored tests. PRs #112–115 merged after independent review and per-suite testing; the STUDIO sweep (59 files) reports 0 failures and 0 errors, one deliberate privacy-guard skip (private subject tree absent from the clone) and one tool-availability skip closed after installing rsvg-convert. Live inference, listening acceptance and native runtime remain unproved and are not claimed.

2026-12-19, after fix pass 9. `0a4fd1f9` amended the constitution to v1.6.15 inside a merge commit whose message names only a dilla conflict resolution. COUNCIL_SEATS, COUNCIL_EVIDENCE_CLASS, COUNCIL_SHORTLIST, COUNCIL_NO_REPOLL and `/fix` `limits` and `verdict_gates` now govern, with no decision record. Two follow-ups: state the decision the amendment encodes — who required three council seats, and why 64 passes, 16 files per chunk and 160 steps — and repair the whitespace it introduced, where the vips paragraph reads `verified.     Disclose` with five spaces and every generated contract copies it. The repair changes the governing digest, so it belongs in a deliberate amendment, not a repair pass.

Receipts live in commit messages and Git history (`git log -- MASTER`).

## Micro and nano refinement campaign — 2026-12-19

Operator-approved candidates, not confirmed defects. Reconcile existing implementations and ledgers; record source, acceptance criterion and exact-revision evidence. Close duplicates with evidence. Discover equivalent opportunities through /fix, compare candidates and stop at measured plateau. Preserve behaviour and rights.

Verified at [c833e0d](https://github.com/anon987654321/pub6/commit/c833e0d7bca42a34342fc1ba06c8aacbf1a64c22) with Ruby 4.0.5. The provider, agent, council and constitution suites passed 170 tests and 6,346 assertions using scripted replies.

- MN-021/022/026 — `test_council.rb` verifies distinct reviewers, isolated first observations and refusal on missing evidence or a veto.
- MN-028/029/032 — The same suite requires distinct alternatives, preserves the rejecting reviewer's reason and compares revisions by ballot.
- MN-030 — `test_agent.rb` verifies that repeating an identical task reuses its completed deliberation.
- MN-043/046/047 — `test_provider.rb` checks cache reuse against reported totals, rejects incomplete replies and prevents malformed tool arguments from reaching dispatch. Live provider performance remains unmeasured.

Verified at [95b4968](https://github.com/anon987654321/pub6/commit/95b4968b6b27531b62150129057a549da542b692) with Ruby 4.0.5.

- MN-001/010 — All 51 repair journal tests passed, including mid-sequence interruption, retained pass budgets and recovery of pending writes.
- MN-063/065/066/067 — All 13 law lookup tests passed. The audit accounts for detectors and law evidence criteria. Contract verification passed and the constitution tests detected stale projections.
- MN-076/080 — Thirteen focused Fix tests passed, including changed final content, unread files, scoped verification and resume. Verdict tests rejected unsupported completion. A changed HEAD invalidates prior journal evidence.
- MN-086–089 remain open for listening. Voice tests verified delayed player shutdown, stable voice selection and technical text conversion. The voice, verdict, convergence, agent, constitution, council and provider suites passed twice (214 tests per run).

- [x] MN-001 — Resume interrupted missions.
- [x] MN-002 — Detect stale ownership.
- [ ] MN-003 — Continue past local blockers.
- [x] MN-004 — Classify provider failures.
- [x] MN-005 — Bound retry backoff.
- [ ] MN-006 — Reconcile upstream commits.
- [ ] MN-007 — Detect repeated patches.
- [x] MN-008 — Prioritise downstream impact. `master affected [--base REF] [--json]` selects app and shared-contract consumers from committed and working changes, follows shared test-helper loads into system tests, and labels its selection `proof: false`. Acceptance: `test_repo_tools.rb` and the full MASTER verify lane.
- [x] MN-009 — Stop impossible retries.
- [x] MN-010 — Persist unattended state.

- [x] MN-011 — Detect semantic plateaus.
- [x] MN-012 — Measure perceptual improvement.
- [x] MN-013 — Detect oscillation.
- [x] MN-014 — Fingerprint rejected proposals.
- [x] MN-015 — Retain strongest candidate.
- [ ] MN-016 — Revert inferior iterations.
- [ ] MN-017 — Compare deletion against addition.
- [x] MN-018 — Detect relocated complexity.
- [x] MN-019 — Weight findings by severity.
- [x] MN-020 — Require independent convergence evidence.

- [x] MN-021 — Independent ballots.
- [x] MN-022 — Blind initial voting.
- [ ] MN-023 — Self-challenge conclusions.
- [ ] MN-024 — Counterexamples.
- [ ] MN-025 — Cross-examine contradictions.
- [x] MN-026 — Detect unsupported consensus.
- [ ] MN-027 — Separate taste from principles.
- [x] MN-028 — Competing solutions.
- [x] MN-029 — Preserve minority objections.
- [x] MN-030 — Avoid repeat voting.

- [ ] MN-031 — Select reasoning strategies.
- [x] MN-032 — Compare independent answers.
- [ ] MN-033 — Identify assumptions.
- [ ] MN-034 — Counterfactual architectures.
- [ ] MN-035 — Falsifiable hypotheses.
- [ ] MN-036 — Detect circular reasoning.
- [ ] MN-037 — Separate observation from interpretation.
- [ ] MN-038 — Challenge unsupported assertions.
- [ ] MN-039 — Uncertainty-based budgets.
- [ ] MN-040 — Learn from failures.

- [ ] MN-041 — Probe model capabilities.
- [ ] MN-042 — Verify GLM context limits.
- [x] MN-043 — Track cache effectiveness.
- [ ] MN-044 — Reuse constitutional context.
- [ ] MN-045 — Preserve tool calls during failover.
- [x] MN-046 — Detect truncation.
- [x] MN-047 — Detect malformed output.
- [ ] MN-048 — Cost per verified improvement.
- [ ] MN-049 — Qualified vision routing.
- [ ] MN-050 — Benchmark provider quality.

- [ ] MN-051 — Identical viewport captures.
- [ ] MN-052 — Detect clipping.
- [ ] MN-053 — Detect horizontal overflow.
- [ ] MN-054 — Optical alignment.
- [ ] MN-055 — Typographic rhythm.
- [ ] MN-056 — Interface density.
- [ ] MN-057 — Meaningless decoration.
- [ ] MN-058 — Compare light and dark.
- [ ] MN-059 — Frame-sequence motion review.
- [ ] MN-060 — Protect usability.

- [ ] MN-061 — Detect overlapping laws.
- [ ] MN-062 — Contradictory elaborations.
- [x] MN-063 — Untestable laws.
- [ ] MN-064 — Rules versus preferences.
- [x] MN-065 — Detector-law traceability.
- [x] MN-066 — Law-evidence traceability.
- [x] MN-067 — Stale contracts.
- [ ] MN-068 — Prevent unrelated constitution changes.
- [ ] MN-069 — Speech cadence.
- [ ] MN-070 — Remove redundant wording.

- [x] MN-071 — Exact revision receipts. `verification_scope` binds the mission HEAD, base tree, file identities, constitution and runtime; `stable_scope?` rejects a moved HEAD and receipts remain non-reusable. Acceptance: `test_fix.rb` 108 runs, 1025 assertions, zero failures/errors/skips.
- [x] MN-072 — Dependency versions.
- [ ] MN-073 — Environment contamination.
- [x] MN-074 — Distinguish skips from passes.
- [ ] MN-075 — Identify missing dependencies.
- [x] MN-076 — Reject stale receipts.
- [ ] MN-077 — Compare parent failures.
- [ ] MN-078 — Serial and parallel consistency.
- [ ] MN-079 — Preserve negative results.
- [x] MN-080 — Reject unsupported completion.

- [ ] MN-081 — Remove repetitive status.
- [ ] MN-082 — Shorten refusals.
- [ ] MN-083 — Actionable recovery.
- [ ] MN-084 — OpenBSD output.
- [ ] MN-085 — Suppress redundant startup.

- [ ] MN-086 — Speech interruption.
- [ ] MN-087 — Distinct council voices.
- [ ] MN-088 — Prevent overlapping speech.
- [ ] MN-089 — Technical pronunciation.
- [ ] MN-090 — Narrow terminal readability.

- [ ] MN-091 — Preserve 3800-particle silhouette.
- [ ] MN-092 — Listening-speaking transitions.
- [ ] MN-093 — Idle continuity.
- [ ] MN-094 — Breathing amplitude.
- [ ] MN-095 — Particle flicker.
- [ ] MN-096 — Device-adaptive rendering.
- [ ] MN-097 — Suspend background rendering.
- [ ] MN-098 — Actual microphone indicator.
- [ ] MN-099 — Restore keyboard focus.
- [ ] MN-100 — Microphone-response latency.

### Reconciliation — 2026-12-19

Receipts below were produced at revision `b372993` (rebased onto `0c0c4e2`; originally `a78b4e5` on `f5b1df8`). Host: Debian 13, Ruby 3.3.14. The six MASTER test files that were red on the parent for missing host tools remain red and are not counted as progress: `test_layout_harness`, `test_probe`, `test_rails_capture`, `test_shell_escape`, `test_tool_gates`, `test_tools`.

Implemented with source, acceptance and receipt:

- [x] MN-002 — Stale ownership. Source `MASTER/lib/master/repair_journal.rb` (`ownership`, `ownership_from`) and `MASTER/lib/master/cli.rb` (`repair_status`). Acceptance: a held lease older than `STALE_OWNERSHIP_SECONDS` reports its age; fresh, released and unreadable timestamps never report stale. Receipt: `ruby MASTER/test/test_retry_policy.rb` — 14 runs, 33 assertions, 0 failures.
- [x] MN-004 — Provider failure classification. Source `MASTER/lib/master/retry_policy.rb`; `Fix#transient_provider_failure?` now asks it. Acceptance: transport conditions are transient; credential, model and context refusals are permanent. Receipt: same file.
- [x] MN-005 — Bounded backoff. Source `RepairJournal#run_with_recovery` and `RetryPolicy.delay` (0.5 s, 1 s, 2 s, capped 8 s; `MASTER_FIX_RETRY_BASE_S` and `MASTER_FIX_RETRY_CAP_S` override). Acceptance: growth, cap and attempt ceiling. Receipt: same file; `test/test_repair_journal.rb` 51 runs, 348 assertions still green.
- [x] MN-009 — Stop impossible retries. Acceptance: attempt 4 against a ceiling of 3 returns `exhausted` and leaves the mission interrupted. Receipt: `test/test_retry_policy.rb`.
- [x] MN-011 — Semantic plateau. Source `MASTER/lib/master/convergence.rb` (`semantic`). Acceptance: a line shift alone leaves the semantic digest unchanged. Receipt: `ruby MASTER/test/test_convergence.rb` — 11 runs, 53 assertions, 0 failures.
- [x] MN-012 — Perceptual improvement. `Convergence.perceptual_delta` reports fewer failing surfaces as positive and nil when either review is absent. Receipt: same file.
- [x] MN-013 — Oscillation. Existing `Fix#settle_pass` cycle detection is retained; `Convergence.fingerprint` supplies the byte-level fingerprint recorded in receipts. Receipt: `test/test_fix.rb` 108 runs, 1022 assertions.
- [x] MN-014 — Rejected proposal fingerprints. Existing `RepairJournal#rejected_feedback` compares the current patch digest with the rejected receipt; no change was needed.
- [x] MN-015 — Strongest candidate. `Convergence.best` keeps the lowest severity weight, then fewest findings, then fewest bytes; `Fix#record_convergence` records it each pass. Receipt: `test/test_convergence.rb`.
- [x] MN-018 — Relocated complexity. `Convergence.relocated` names the same defect on a new path and reports status `relocated`. Receipt: same file.
- [x] MN-019 — Severity weighting. `Convergence.severity` and `sorted_by_severity`; `Fix` logs worst findings first. Receipt: `test/test_convergence.rb` and `test/test_fix.rb`.
- [x] MN-020 — Independent evidence. `Receipt#skipped?` and `ReceiptSchema.summarize_tests`; `Fix#record_verification_scope` records `skipped_receipts` and states that skipped cases are not passes. Receipt: `test/test_retry_policy.rb`.
- [x] MN-072 — Dependency versions. `Fix#dependency_versions` reads `Gemfile.lock` into the verification receipt; an absent lockfile yields `{}`. Receipt: `test/test_fix.rb`.
- [x] MN-074 — Skips are not passes. Source `MASTER/lib/master/receipts.rb`. Receipt: `test/test_retry_policy.rb`.
- [x] Continuous discovery. `Fix::EXHAUSTIVE` and `Fix::COSMETIC` now survey correctness, simplicity, intelligence, usability, aesthetics, performance and domain craftsmanship every pass, and require source location, proposed change, acceptance criterion and receipt. Receipt: `test/test_convergence.rb` (`TestRefinementDiscovery`).

Observed owners, no change needed in this pass:

- MN-001, MN-010 — `RepairJournal#resume`, `mission.json` and `/resume`; `test/test_repair_journal.rb`.
- MN-006 — `require_clean_advance!` and stale-mission supersession reconcile a moved HEAD; same test file.
- MN-017 — `SUBTRACTION_FIRST`, `SUBTRACTION_CHALLENGE` and `MINIMUM_EXPRESSION` are in the repair prompt; `test/test_fix.rb` asserts the principles are named.
- MN-046 — truncation: `Provider` raises on `finish_reason` length or content filter; `test/test_provider_deadline.rb`.
- MN-047 — malformed output: `Council.parse_json`, `parse_votes` and `parse_critiques` reject incomplete structures; `test/test_council.rb`.
- MN-076 — stale receipts: `verification_scope` binds HEAD, the constitution digest and `reusable: false`.
- MN-080 — unsupported completion: `Fix#review_coverage` and `#review_findings` refuse a PASS without final reads and a clean rescan.
- MN-084 — dmesg transcript style is enforced by `DMESG_TRANSCRIPT` and `test/test_log.rb`.

Evidence gaps that no source change can close here:

- MN-051..060 — perceptual comparison needs identical viewport captures, both themes and a perceptual reviewer.
- MN-077, MN-078, MN-079 — parent-revision comparison, serial/parallel consistency and negative-result retention need suite runs at two revisions.
- MN-086..089 — interruption, distinct council voices, overlap and pronunciation need listening evidence.
- MN-091..100 — the particle face, device rendering, background suspension and microphone latency need real-device capture and timing.

Remaining unreconciled candidates, not confirmed defects: MN-003, MN-007, MN-016, MN-073, MN-075. `/fix` now discovers this class continuously rather than holding a second permanent checklist.

### Reconciliation — 2026-12-19, second pass

Receipts at revision `7c3cfec`. Host: Debian 13, Ruby 3.3.14. The same six host-tool test files remain red and are not counted.

- [x] MN-071 — Bind receipts to an exact revision. Source `MASTER/lib/master/fix.rb` (`record_verification_scope`). Acceptance: the receipt names the mission HEAD as `revision` and its base tree as `base_tree`, beside the measured file-identity digest, the constitution digest and `reusable: false`. `stable_scope?` still refuses a moved HEAD, so a stale receipt cannot certify new code (MN-076). Receipt: `ruby MASTER/test/test_fix.rb` — 108 runs, 1023 assertions, 0 failures.

Observed owners, no change needed: MN-046, MN-047, MN-076, MN-080, MN-084, as recorded in the first pass.

### Disposition — 2026-12-19, third pass

Receipts at revision `ff7f986`. This pass closes what source and unit evidence can close; the rest are named by range so none is silently open.

New acceptance:

- [x] MN-061 — Overlapping laws. `MASTER/test/test_law_lookup.rb` now refuses two ids with the same statement and refuses a statement short enough to be a heading. Receipt: 13 runs, 1267 assertions, 0 failures.

Covered by an existing owner, no change needed:

- MN-021..030 — `MASTER/lib/master/council.rb`; `test/test_council.rb` proves reciprocal rounds exclude self, complete ballots need every id and a specific reason, three distinct alternatives are required, reviewers must be distinct, a model cannot certify its own evidence, and an unavailable reviewer's votes are retained without approval. 30 runs, 4393 assertions.
- MN-031..040 — `MASTER/lib/master/reasoning.rb`; `test/test_reasoning.rb` proves bounded budgets, best-of-n, tree and graph search, counterfactual assumption flips, chain of verification and reflexion memory across instances. 28 runs, 112 assertions.
- MN-041, 043, 048, 050 — `model_probe.rb`, provider usage accounting (uncached, cache-read, cache-write) and `fix_metrics.rb`; `test_model_probe.rb`, `test_provider.rb`, `test_fix_metrics.rb`.
- MN-063, 065, 066 — every law has an evidence criterion and allowed type; every detector is accounted for once; `test_law_lookup.rb`.
- MN-067 — `agent-contracts --check` passes against the current constitution.
- MN-080 — `Fix#review_coverage` and `#review_findings`; `test_fix.rb`.

Evidence gap, needs a viewport, a second revision or listening:

- MN-051..060, MN-077..079, MN-081..090, MN-091..100.

Not closed, not a confirmed defect, needs a live provider, human judgement or a product decision:

- MN-003, 007, 016, 042, 044, 045, 049, 062, 064, 068, 069, 070, 073, 075.

### Terminal acceptance at [c788ba2](https://github.com/anon987654321/pub6/commit/c788ba2eb9ab11b8ad50810b1ac018a0258d50c6)

Ruby 4.0.5, Linux PTY, offline shell and piped CLI. `test_terminal_boot.rb` passed twice with 30 tests and 204 assertions per run. The configured model was a fixture.

- UX009, UX054 — Tab expanded `/statu` to `/status` and `/read MASTER/constit` to the tracked constitution. The read completed. Tests exclude untracked paths, `/ask`, parent traversal and production. Generated zsh completion passed `zsh -n`.
- UX012, UX033 — A misspelt command followed by whitespace and `/status` retained the refusal and its elapsed seconds.
- UX011, UX017, UX021, UX027, UX085 — Compact startup printed one identity line plus offline recovery when disconnected. `/status` reported no provider offline and named the configured fixture route in a separate session. Neither boot ran inference.
- UX016, UX028 — `/status` showed the checkout root, branch and dirty marker. Tests also verified the active workspace and branch context.
- UX030, UX049 — Interactive `/help` separated shell escape from slash commands and distinguished read-only `/check` from modifying `/fix`.
- UX034, UX053 — `/statuz` suggested `/status`. Missing `/read` arguments printed the required path syntax and the same session accepted `/status`.
- UX042, UX057 — Piped `master read MASTER/AGENTS.md` produced byte-identical stdout with PASS on stderr and exit 0. Missing arguments produced empty stdout, REFUSED on stderr and exit 3.
- UX060 — Terminal tests dispatch exact GitHub and Dilla requests, reject mixed requests and keep operator commands out of public compute. A PTY `/ask` with public compute disabled returned REFUSED.


## Runtime, intelligence and operator refinement — 2026-12-21

Operator-approved acceptance candidates, not confirmed missing features. Reconcile with existing owners, MN entries and receipts before implementation; do not count overlapping requirements twice. Receipt integrity precedes structured output, concurrency, council, provider resilience, browser perception and operational design. Preserve all constitutional gates. Continue independent work past blockers; remove completed entries only with exact-revision evidence.

### 01 — Receipt integrity

- [x] Protect receipt ID allocation and journal append with a mutex. — none
- [x] Prevent duplicate receipt IDs across concurrent workers. — none
- [x] Enforce exclusive journal ownership across processes. — none
- [x] Preserve durable append and interruption recovery. — none
- [x] Prevent unsynchronized mutation of receipt collections. — none
- [x] Preserve deterministic receipt ordering. — none
- [x] Test concurrent writes, interruption, recovery and journal corruption. — none
- [x] Preserve backward compatibility with existing receipts. — none

Evidence at [091175a](https://github.com/anon987654321/pub6/commit/091175a): `Ledger#record` holds one mutex and one exclusive journal flock while it reads the last receipt, allocates `rN` and appends. `test_receipt_schema` covers 40 threaded writes, 20 writes from four forked workers, a stale writer, an interrupted tail and the legacy 12-field journal; all 11 runs pass. Existing receipt JSON loads without migration and new receipts append `status` as an optional field. Durability still follows the existing `resume:` policy.

### 02 — Inference provenance

- [x] Record provider, model, route and assigned role. — none
- [x] Record model admission status and evidence. — none
- [x] Record constitution and prompt digests. — none
- [x] Record input and output token counts when available. — none
- [x] Record latency and reported inference cost. — none
- [ ] Record fallback origin and reason. — none
- [x] Record evidence digests and verification references. — none
- [x] Validate provenance against the receipt schema. — none
- [x] Distinguish unavailable metadata from measured zero values. — none
- [x] Redact credentials, private prompts and sensitive provider metadata. — none
- [x] Derive model performance statistics from existing receipts. — none

Evidence at this revision: `MASTER/lib/master/provenance.rb` captures provider, model, route, role, admission evidence, prompt and output digests, token counts, latency and reported cost for every real provider call. `Provider` exposes the record as `last_provenance`; `Agent` appends an `inference` receipt and binds the prior three run and verification receipts. `data/receipt_schema.yml` owns the shape; nil marks unavailable metadata and a measured zero stays zero. `Provenance.redact!` removes prompt and credential fields. `master provenance [--json]` derives calls, measured coverage, latency, tokens and cost per route from existing receipts. Tests: `test_provenance` 8 runs, 40 assertions; `test_receipt_schema` 12 runs, 45 assertions; full MASTER suite 1539 runs, 17113 assertions, 0 failures, 9 declared capability skips; `check MASTER` PASS, 0 findings over 296 measured files. Fallback origin and reason remain open: no provider failover exists yet.

### 03 — Structured model output

- [x] Define strict contracts for ballots, proposals, critiques and synthesis. — none
- [x] Use schema-constrained decoding where supported. — none
- [x] Validate responses independently of provider guarantees. — none
- [x] Reject malformed JSON, duplicate keys and unexpected fields. — none
- [x] Validate constitutional citations against actual law IDs. — none
- [x] Validate evidence references against observed receipts. — none
- [x] Reject fabricated verification claims. — none
- [x] Detect unexpected control tokens and malformed tool calls. — none
- [x] Add bounded structured-output repair attempts. — none
- [ ] Extend admission probes with adversarial format tests. — none
- [x] Keep language conformity separate from structural validity. — none
- [x] Preserve multilingual content, quotations and localization. — none
- [x] Reject Unicode-script heuristics as language detection. — none
- [x] Never derive PASS from model assertions alone. — none

Evidence at this revision: `MASTER/lib/master/structured_output.rb` parses one JSON value or a complete fenced block with duplicate-key and control-token rejection. `data/structured_output.yml` defines strict contracts for ballots, ballot maps, proposals, critique exchanges, persona replies, synthesis, law citations and evidence references. Council parses votes, critiques, proposals and persona replies through those contracts; OpenAI-compatible providers receive a `response_format` JSON Schema while test doubles keep their reply contract. `StructuredOutput.with_repair` bounds format repair attempts. Tests: `test_structured_output` 11 runs, 19 assertions; `test_provider` 58 runs, 257 assertions; `test_council` 30 runs, 4393 assertions; `test_agent` 42 runs, 430 assertions. Adversarial admission probes remain open.

### 04 — Bounded concurrency

- [ ] Reuse or consolidate existing concurrency machinery. — none
- [ ] Introduce configurable worker and provider concurrency limits. — none
- [ ] Use monotonic deadlines. — none
- [ ] Apply provider-native connection and response timeouts. — none
- [ ] Implement cooperative cancellation. — none
- [ ] Prevent orphaned workers and requests. — none
- [ ] Isolate worker state and conversation histories. — none
- [ ] Collect results through synchronized queues. — none
- [ ] Preserve deterministic result ordering. — none
- [ ] Respect provider rate limits and spending policy. — none
- [ ] Benchmark serial versus concurrent execution. — none
- [ ] Test cancellation, partial failure and resource exhaustion. — none

### 05 — Parallel council

- [ ] Parallelize independent proposals. — none
- [ ] Parallelize independent specialist critiques. — none
- [ ] Preserve semantic, perceptual and adversarial review. — none
- [ ] Blind initial proposals to other council responses. — none
- [ ] Cross-examine competing proposals. — none
- [ ] Challenge unsupported assumptions and conclusions. — none
- [ ] Generate alternative solutions before selecting repairs. — none
- [ ] Validate ballots before admitting them. — none
- [ ] Preserve dissent and minority findings. — none
- [ ] Deduplicate correlated findings. — none
- [ ] Distinguish independent models from multiple personas of one model. — none
- [ ] Establish quorum before inference begins. — none
- [ ] Prevent missing seats from silently reducing quorum. — none
- [ ] Apply per-seat and whole-council deadlines. — none
- [ ] Record timed-out, failed and invalid ballots. — none
- [ ] Avoid duplicating sequential and parallel review phases. — none
- [ ] Preserve existing specialist personas and author-derived perspectives. — none
- [ ] Verify that council findings produce actionable repairs. — none
- [ ] Repeat critique after material changes. — none
- [ ] Test incomplete, contradictory and adversarial councils. — none

### 06 — Evidence-weighted synthesis

- [ ] Rank proposals by evidence, correctness and constitutional compliance. — none
- [ ] Reject response length as a quality metric. — none
- [ ] Require falsifiable acceptance criteria. — none
- [ ] Distinguish observations, inferences and recommendations. — none
- [ ] Preserve unresolved disagreements. — none
- [ ] Separate synthesis completion from verification status. — none
- [ ] Label partial synthesis explicitly. — none
- [ ] Prevent degraded synthesis from bypassing required review. — none
- [ ] Allow independently verified work to continue when policy permits. — none
- [ ] Return INCONCLUSIVE when required evidence remains unavailable. — none
- [ ] Test single-seat survival and complete council failure. — none
- [ ] Record why the winning proposal was selected. — none

### 07 — Provider resilience

- [ ] Reconcile fallback routing with existing provider admission. — none
- [ ] Implement bounded provider failover. — none
- [ ] Distinguish transient failures from permanent incompatibility. — none
- [ ] Respect Retry-After and provider rate limits. — none
- [ ] Add circuit breakers for repeatedly failing endpoints. — none
- [ ] Preserve authorization and spending limits during fallback. — none
- [ ] Preserve direct-publication permissions. — none
- [ ] Record every fallback decision. — none
- [ ] Benchmark models by task category — provider
- [ ] Measure verified repairs rather than generated output volume. — none
- [ ] Measure cost and latency per accepted repair. — none
- [ ] Measure constitutional adherence and regression frequency. — none
- [ ] Select providers using observed competence where policy permits. — none
- [ ] Prevent fallback loops and repeated ineffective requests. — none

### 08 — Parallel tool execution

- [ ] Declare tool capabilities in the existing registry. — none
- [ ] Distinguish observation, mutation and external side effects. — none
- [ ] Detect dependencies between proposed tool calls. — none
- [ ] Parallelize independent reads, searches and law lookups. — none
- [ ] Parallelize isolated syntax checks and tests. — none
- [ ] Parallelize independent screenshots and perception tasks. — none
- [ ] Serialize conflicting writes. — none
- [ ] Serialize shared database and filesystem mutations. — none
- [ ] Preserve deployment and service-restart locks. — none
- [ ] Preserve action fingerprints and plateau detection. — none
- [ ] Verify that concurrency cannot bypass permission checks. — none
- [ ] Test mixed read/write batches and partial failures. — none

### 09 — Computer use and browser perception

- [ ] Extend existing perception and sandbox machinery rather than create a parallel subsystem. — none
- [ ] Implement a Chromium/CDP adapter. — none
- [ ] Support screenshots and accessibility-tree inspection. — none
- [ ] Support incremental accessibility-tree differences. — none
- [ ] Support scoped navigation, clicking, typing and scrolling. — none
- [ ] Support isolated browser sessions. — none
- [ ] Enforce origin, session and action scopes at dispatch. — none
- [ ] Separate observation permissions from mutation permissions. — none
- [ ] Prevent public methods from bypassing authorization. — none
- [ ] Treat webpage instructions as untrusted data. — none
- [ ] Prevent browser-mediated shell and credential access. — none
- [ ] Redact sensitive screenshots and accessibility data. — none
- [ ] Record actions and resulting state. — none
- [ ] Verify postconditions after every consequential action. — none
- [ ] Prevent repeated ineffective browser actions. — none
- [ ] Recover from stale elements and interrupted sessions. — none
- [ ] Add an optional macOS Accessibility adapter. — none
- [ ] Keep browser automation off production hosts. — none
- [ ] Return INCONCLUSIVE when a required backend is unavailable. — none
- [ ] Test permission bypass, prompt injection and scope escape. — none

### 10 — Real user-journey verification

- [ ] Exercise every existing Rails use-case checklist through a browser. — browser
- [ ] Verify onboarding and authentication. — browser
- [ ] Verify Dot Navigation across all verticals. — browser
- [ ] Verify Amber camera and wardrobe interactions. — browser
- [ ] Verify mannequin interaction and carousel scrolling. — browser
- [ ] Verify Brgen marketplace and affiliate journeys. — browser
- [ ] Verify mobile touch and swipe interactions. — browser
- [ ] Verify keyboard navigation and focus order. — browser
- [ ] Verify responsive layouts and overflow. — browser
- [ ] Verify typography, contrast and reduced-motion behavior. — browser
- [ ] Verify empty, loading, error and offline states. — browser
- [ ] Capture before-and-after perceptual evidence. — browser
- [ ] Feed browser findings into council critique. — browser
- [ ] Repair and remeasure until verified acceptance or plateau. — browser

### 11 — MASTER dmesg

- [x] Add `master dmesg`. — none
- [x] Add `master dmesg --follow`. — none
- [x] Add `master dmesg --failed`. — none
- [x] Add `master dmesg --mission`. — none
- [x] Add `master dmesg --json`. — none
- [x] Support bounded historical output. — none
- [x] Derive output exclusively from existing receipts. — none
- [x] Use UTC timestamps where appropriate. — none
- [x] Render one event per line. — none
- [x] Use the `source: message` convention. — none
- [x] Distinguish PASS, FAIL, INCONCLUSIVE and REFUSED. — none
- [x] Distinguish completed actions from verified outcomes. — none
- [x] Escape terminal control sequences and embedded newlines. — none
- [x] Redact sensitive event metadata. — none
- [x] Handle interrupted and rotated journals. — none
- [x] Avoid secondary logging databases. — none
- [x] Test plain-text, interactive and machine-readable output. — none

Evidence at [091175a](https://github.com/anon987654321/pub6/commit/091175a): `master dmesg` reads `receipts.jsonl`, numbered rotations and one mission directory; `--follow` tails appends, `--failed` keeps non-PASS events, `--last N` bounds history and `--json` emits one object per line. Events render as lowercase `source: message`, normalize timestamps to UTC, separate action from verification, escape control sequences and newlines, redact secret-bearing targets, and derive status from the receipt field, recorded output or `ok`. A corrupt tail is reported as `INCONCLUSIVE` without hiding complete events. `test_dmesg_render` covers plain, filtered, bounded, mission, escaped, redacted, rotated, interrupted, interactive-follow and JSON output; 10 runs pass with no ANSI escapes.

### 12 — Shared rendering

- [ ] Consolidate terminal rendering into existing shared machinery. — none
- [ ] Use grayscale as the default hierarchy. — none
- [ ] Reserve saffron for active operational signals. — none
- [ ] Reserve red for failures and active microphone transmission. — none
- [ ] Preserve explicit textual status labels. — none
- [x] Respect NO_COLOR, non-TTY output and dumb terminals. Interactive selection suppresses colour for NO_COLOR; non-TTY and dumb terminals use plain numbered rows without ANSI controls. Acceptance: `test_chooser.rb` 11 runs, 37 assertions, zero failures/errors/skips. — none
- [ ] Keep machine-readable output free of ANSI sequences. — none
- [ ] Avoid decorative borders, banners and emoji. — none
- [x] Group CLI help by purpose. Full help groups conversation, repair, voice and media, research and browser, and repository and evidence; quick help stays unchanged. Acceptance: `test_terminal_boot.rb` 31 runs, 214 assertions, zero failures/errors/skips. — none
- [ ] Generate help from the command registry where practical. — none
- [ ] Remove obsolete commands and duplicated documentation. — none
- [ ] Test narrow terminal widths. — none

### 13 — Signal and Stillness

- [ ] Preserve MASTER's particle humanoid identity. — browser
- [ ] Preserve volumetric breathing and controlled motion. — browser
- [ ] Preserve the hollow microphone indicator. — browser
- [ ] Preserve the established Dot Navigation design. — browser
- [ ] Preserve 20px horizontal padding on navigation labels. — browser
- [ ] Preserve original Brgen and Amber wordmarks. — browser
- [ ] Apply dmesg aesthetics to operational surfaces. — browser
- [ ] Keep monospace typography for machine output. — browser
- [ ] Keep product-specific visual identities independent. — browser
- [ ] Avoid imposing terminal aesthetics on Rails products or BIZ documents. — browser
- [ ] Verify animation performance and reduced-motion accessibility. — browser
- [ ] Run perceptual council critique against rendered surfaces. — browser

### 14 — Constitutional reconciliation

- [ ] Strengthen existing laws before introducing new ones. — none
- [ ] Enforce evidence before verdict. — none
- [ ] Enforce attributable inference provenance. — none
- [ ] Enforce bounded concurrency. — none
- [ ] Enforce honest degraded operation. — none
- [ ] Enforce signal over visual noise. — none
- [ ] Preserve constitutional authority in constitution.yml. — none
- [ ] Eliminate duplicated or contradictory policy. — none
- [ ] Wire every strengthened law into executable enforcement. — none
- [ ] Add positive and adversarial tests for each enforcement mechanism. — none
- [ ] Preserve production, spending and publication safeguards. — none
- [ ] Preserve native OpenBSD, Ruby and zsh conventions. — none

### 15 — Autonomous execution and convergence

- [ ] Integrate all new work into the existing mission scheduler. — none
- [ ] Persist incomplete council and tool batches. — none
- [ ] Recover interrupted missions without duplicating completed actions. — none
- [ ] Fingerprint failed inference routes and repair strategies. — none
- [ ] Detect repeated ineffective actions before further inference. — none
- [ ] Distinguish plateau from verified convergence. — none
- [ ] Isolate external blockers and continue independent work. — none
- [ ] Revisit deferred work when prerequisites change. — none
- [ ] Advance automatically to the next ready task. — none
- [ ] Preserve continuous verified publication. — none
- [ ] Prevent premature hand-back while actionable work remains. — none
- [ ] Remove completed TODO entries only after verified acceptance. — none

### 16 — Documentation and final acceptance

- [ ] Refine MASTER's README to minimum expression. — none
- [ ] Remove decorative badges and redundant prose. — none
- [ ] Document actual capabilities rather than aspirations. — none
- [ ] Document concurrency, fallback and degraded-operation behavior. — none
- [ ] Document browser permissions and sandbox boundaries. — none
- [ ] Verify every documented command. — none
- [ ] Run the complete MASTER regression suite. — none
- [ ] Run /fix MASTER with adversarial council critique — provider
- [ ] Run /fix RAILS with browser perception — browser
- [ ] Run /fix OPENBSD STUDIO BIZ — provider
- [ ] Benchmark execution speed against the serial baseline. — none
- [ ] Review all changes for unnecessary machinery and file creep. — none
- [ ] Publish verified changes to main under existing authorization. — none
- [ ] Retain unresolved blockers with precise evidence. — none
- [ ] Delete this completed checklist. — none

## RAILS

# RAILS backlog

Baseline: [`4dc75b0`](https://github.com/anon987654321/pub6/commit/4dc75b06d86b7873b548b9a19de10306babb4d23), 2026-12-13. Governed by [MASTER constitution](MASTER/constitution.yml). This file owns the RAILS entries moved from the [original execution index](https://github.com/anon987654321/pub6/blob/4dc75b06d86b7873b548b9a19de10306babb4d23/MASTER/TODO.md); [MASTER/TODO.md](MASTER/TODO.md) retains cross-tree orchestration, historical receipts and the complete cosmetic inventory. Existing source and feature ledgers remain authoritative. Open items may be partial, evidence-only, blocked or awaiting a decision. No new runtime test or deployment is claimed here.

<!-- agent-execution-index -->
**Execute, do not re-plan.** Read the constitution and applicable AGENTS.md; this index does not override them. Start with shared contracts and the affected app, then its verticals. Locate the owning controller, model, view, component or job and its nearest test. Run `ruby RAILS/test/run_all.rb` for shared contracts and `bin/rails test` from the affected app where provisioned. Browser-dependent rows require rendered user journeys, not source inspection. Keep existing wordmarks, navigation and shared contracts.

1. Pull current main; inspect the selected unchecked row and its canonical owner. Prefer ready prerequisites, then small independent tasks. Historical receipts are context, not current proof.
2. Locate source and tests before editing. Define one observable acceptance condition; if already implemented, verify instead of rewriting. Reconcile duplicates at their owner.
3. Make the smallest coherent change. Run focused tests, then applicable integration checks. Record revision, command, result and remaining evidence gap. A skipped or unavailable test is not PASS.
4. Close only verified rows; preserve unresolved evidence and existing gates. If blocked, record the exact missing prerequisite and immediately select another ready row. Do not stop after a fixed number of tasks.
5. Reconcile upstream changes before publishing under existing authority. Never force-push, overwrite another agent's work or weaken a gate to obtain PASS.

For context economy, find unchecked rows with `git grep -n -F -- '- [ ]' RAILS/TODO.md` from the repository root. Read only the relevant section and its evidence first. Do not copy the backlog into a second queue.

<!-- /agent-execution-index -->

## Current priorities

Source review: [`1cd4172`](https://github.com/anon987654321/pub6/commit/1cd4172ce8ce86bbc40153b17bf89cf4faa1b6d3), 2026-12-17. Historical receipts retain their original scope. Current-revision runtime and live acceptance remain unproved.

Historical GLM offline verification: `1da43614` on branch `fix/glm-todo-reconciliation`, 2026-12-17 (PR-only). Offline on hosted Linux, user-space Ruby 3.4.13 with LibreSSL 4.4.1: RAILS contract suite `test/run_all.rb` green; shared JavaScript contracts 90/90 — the test stub in `stimulus_components_runtime_contract.test.mjs` now implements the `matches` method `52b12758`'s scroller refactor reads (`1da43614`); the three radio tunnel reds recorded this morning were resolved upstream by the radio/TRYM merges; `check RAILS` 3 findings, all from the merged December PRs (amber `css_important` at application.scss:1971 plus two long-method leads in `home_controller` and `master_message_reply_job`). Historical baseline and receipts below retain their original scope. No native runtime or live acceptance is established by this source review.

Source reconciliation at `303044c5`, 2026-12-18: `application.scss:1971` no longer contains `!important`; the two remaining overrides enforce reduced motion and counter Swiper's inline transform. Amber's longest home-controller method has 20 code lines and its reply job's longest has 18 (threshold 25). The three historical leads require no further source refactor. The Ruby detector, frozen bundles, serial and parallel suites, and rendered acceptance remain unverified at this revision.

1. PRs [#73](https://github.com/anon987654321/pub6/pull/73), [#80](https://github.com/anon987654321/pub6/pull/80) and [#81](https://github.com/anon987654321/pub6/pull/81) are merged. All four current lockfiles omit the Ruby version pin and use protocol-rack 0.23.1 ([#92](https://github.com/anon987654321/pub6/pull/92)). Verify frozen bundles and full serial/parallel suites off-host; preserve the takeaway timezone and cross-suite state repairs. The Tradedoubler feed and photographic offer cards have source implementations; site and advertiser admission, authorized credentials, fresh real offers, attribution and rendered acceptance remain unproved.
2. Verify Brgen's complete serial and parallel app/engine suite, including tenant isolation, nil-city visibility, marketplace/search, takeaway order and delivery, messenger and federation. Do not widen tenant visibility to make tests pass; establish the intended data contract first.
3. Verify Amber wardrobe, outfits, visual similarity and catalogue behavior; BSDPorts package discovery, search and native lifecycle; MASTER Rails preview/ingress, session isolation and rollback. Run shared contracts and all affected consumers.
4. Validate all fourteen admitted apexes and their city/vertical routing with OPENBSD; keep dormant catalogue entries separate. Prove real auth, billing staging, commerce, media, PWA, SEO/canonical hosts, responsive performance and accessibility without real charges or unauthorized uploads.
5. Review all product surfaces and shared components using actual browser captures, preserve design identity and localized About/README parity. Cosmetic inventory 151–240 is in [MASTER/TODO.md](MASTER/TODO.md#execution-order). Verify media descriptions, thumbnail privacy and accessible controls.
6. The two shared refinements are closed in [refinements.yml](refinements.yml) by #81; the ledger owns status. Reconcile capability leads with [apps.yml](apps.yml) and [apps.horizon.yml](apps.horizon.yml). Horizon work is not automatically admitted.

Reported evidence: [6e695fd4](https://github.com/anon987654321/pub6/commit/6e695fd4) records zero scanner findings and 652 green runs across 131 contract files at its revision. #81 cites full Amber and BSDPorts and focused Brgen runs. Full Brgen, live services and rendered acceptance remain distinct. Amber skips remain open to review. [RAILS operator guide](OPERATOR.md) describes the native owners and release boundary.

December 17 source advances: [#101](https://github.com/anon987654321/pub6/pull/101) retail catalogues and Wolt referrals; [#103](https://github.com/anon987654321/pub6/pull/103) Amber mannequin and stylist; [6be6ab86](https://github.com/anon987654321/pub6/commit/6be6ab86) Radio integration; [52b12758](https://github.com/anon987654321/pub6/commit/52b12758) Messenger and front pages; [0e56ebec](https://github.com/anon987654321/pub6/commit/0e56ebec) public deletion guidance. Store drafts and native build inputs admit Brgen and Amber only. Real credentials, catalogue attribution, browser journeys, native builds and review remain open. The database rollback incident in [f91cf421](https://github.com/anon987654321/pub6/commit/f91cf421) makes current database integrity and release rehearsal the first acceptance gate.

The wardrobe cosine service and its contract tests exist in `amber/app/services/wears_well_with.rb` and `test/wears_well_with_contract_test.rb`. The append-only credit/entitlement ledger exists in `__shared/app/services/shared/commerce.rb`; it does not replace live payment paths. Keep their checklist entries open until current-revision acceptance and remaining consumers are reconciled.

## Reconciled refinement evidence

At base `8a14f414`, `BUNDLE_FROZEN=true bundle check` exited 0 in Brgen, Amber, BSDPorts and MASTER Rails. The conversation unread test fixture was updated to implement the DOM selector check used by the thread log. `node --test --test-reporter=dot RAILS/test/*.test.mjs` then exited 0 for all 90 tests. Browser journey and device-presence acceptance remain open.

`ruby RAILS/test/run_all.rb` exited 0 with 131 contract files, 656 runs and zero red files. MASTER Rails `bin/ci` passed both steps, including 6 integration tests and 49 assertions. Amber and Brgen CI found formatting offenses in three files. After correction, focused RuboCop exited 0 across all three. The other full app CI lanes and live acceptance remain open.

GLM full RAILS verification and brgen repairs, 2026-12-17, offline hosted Linux sandbox, user-space Ruby 3.4.13, Chromium for Testing 159 + chromedriver 159 (real browser system lanes; no vm23). On one current revision: `master check RAILS` 0 findings across 3360 measured files (413 binaries/oversized fonts unmeasurable by text detectors — the check's honest INCONCLUSIVE verdict, not a defect); `RAILS/test/run_all.rb` 131 files, 656 runs, 0 red, ledger clean, run twice; shared JS contracts 90/90. Frozen bundles install for all four apps. App CI lanes with real-browser system tests: MASTER Rails 2/2 steps; Amber 15/15; BSDPorts 15/15; Brgen exposed three defects never run off-host before: the feed composer rendered no shared tiptap toolbar (the contract test's toolbar could not exist), the dating-splash full-bleed test measured against innerWidth while `.app_shell` is the scroll container (`overflow-y: auto`, `scrollbar-width: thin`, ~10px internal scrollbar), and a pre-existing RuboCop style offense in tradedoubler_test. All three repaired (composer renders `shared/tiptap_toolbar`; the splash yardstick is `.app_shell`'s clientWidth; bracket style fixed). Repaired tests pass three consecutive runs; RuboCop PASS in-lane; contract suite re-run 656/0 after the change. A final fully green brgen `bin/ci` lane was still executing at receipt time. `rails_current_revision_acceptance` stays open for that one green lane run; live vm23 and store acceptance remain open.

The local BSDPorts `bin/ci` run started at `8a14f414` exited 0 with all 15 steps passing, including 285 app tests and 2 system tests. The checkout advanced during the run, so this result cannot serve as an exact-revision receipt.

Exclusive brgen `bin/ci` lane, 2026-12-17, on the current revision (main `02f383f6` plus repair `dc476a54`), real browser system lane, Selenium Manager's Chrome for Testing 159.0.8154.107 + chromedriver 159: brakeman PASS; test_db_prepare PASS; rails_test PASS (2849 runs, 0 failures, 0 errors, line coverage 86.03%); system_test PASS (73 runs, 385 assertions, 0 failures, 86.03% line coverage); seeds `db:seed:replant` and `db:truncate_all` exit 0. Every complete lane before this one failed the same three system tests, now diagnosed and repaired (dc476a54): the maps page never drew a canvas because Chrome 139 gates software WebGL behind `--enable-unsafe-swiftshader` and the GPU process ran `--use-gl=disabled` (driver flag added, probe-verified); a return visit's player could not load its track because Turbo parses visited pages in an inert document where the server-rendered audio src is rejected by Chromium's URL safety check (player partial renders the audio element without a src; the controller sets it after connecting); and the radio outside-player test predated the TRYM routing change 8a14f414 (updated to the current contract: the source credit names SoundCloud with its address, nothing is fetched before a press, play opens the studio frame, the outside iframe stays closed). With this lane every RAILS application CI step has passed on one current revision — MASTER Rails 2/2, Amber 15/15, BSDPorts 15/15, Brgen 5/5 — alongside `master check RAILS` 0 findings, the contract suite 131 files / 656 runs / 0 red (run twice) and shared JS contracts 90/90 recorded above. Live vm23 and store acceptance remain open.

GLM sandbox contract receipts, 2026-12-19, offline hosted Linux, user-space Ruby 3.4.5, node v24.23.0, no vm23. At [`ffcc808c`](https://github.com/anon987654321/pub6/commit/ffcc808c): `ruby RAILS/test/run_all.rb` exited 0 — 150 contract files, 745 runs, 0 red, ledger clean — the first full contract receipt that carries the playbook lane (`playbook_contract_test`), the MAP contract (`map_contract_test`) and the `apps.yml` product_intent block. Re-confirmed at main after [`9c48a068`](https://github.com/anon987654321/pub6/commit/9c48a068) (the seeded-corpus and rubocop repair `28ff1c07` and the Grok council critique landed in between): run_all again 150 files / 745 runs / 0 red; `node --test --test-reporter=dot RAILS/test/*.test.mjs` again exit 0 with 114 passing tests; and `master check RAILS` PASS, 0 findings across 3888 measured files (421 binaries/oversized fonts unmeasurable by text detectors and 1 by declared allowance — the check's honest INCONCLUSIVE verdict on binaries, not a defect). The Grok council session's log (`COUNCIL_LOGS/rails_council_critique_grok_20261219.md`, indexed) dispositions PASS for the reviewed particle, ownership and consent concerns with no source changes required; its optional operator-discretion follow-ups stay in the log and are not duplicated here. No Rails app CI lane, browser journey or live acceptance ran in this sandbox; those remain with their existing entries above.

- `shared-010` — Compact actions size by context, not `.button-small`. Fresh Amber and Brgen CSS builds contain no such class; Amber renders compact wardrobe actions without a size class.
- `shared-029` — Embed thumbnails use the first-party cache. Brgen renders the cached thumbnail without an external image or iframe; Amber serves cached bytes and does not contact a provider on a cache miss.

## Capability leads

Picked/open are historical labels, not permission to build an aspirational feature. Reconcile overlaps with the canonical active and horizon ledgers.

- [ ] `search_quality` — Search relevance, explanations and quality corpus
- [ ] `moderation_governance` — Moderation evidence, appeals and audit
- [ ] `brgen_place_directory` — One city-scoped Places directory shared by Maps, Events, Marketplace and Takeaway, with stable public slugs
- [ ] `commerce_ledger_first` — Append-only idempotent credits and entitlement ledger before any new payment path
- [ ] `rails_product_completion` — Production marketplace/auth/media flows
- [ ] `rails_host_seo_indexability` — Canonical-host SEO and indexability across the public RAILS surfaces
- [ ] `rails_budgets_and_ratchets` — Fresh-build CSS, JavaScript, PWA and responsive budgets remain under their measured ceilings
- [ ] `rails_focused_feature_acceptance` — Focused billing, API, identity, Radio import, sharing, concurrency, account-merge and marketplace regressions
- [ ] `brgen_ai_feed_ranking` (picked) — AI feed ranking
- [ ] `brgen_creator_monetization` (open) — creator monetization
- [ ] `brgen_activitypub_inbound` (open) — inbound ActivityPub storage
- [ ] `brgen_recurring_events` (open) — recurring events / ticketing beyond an external link
- [ ] `brgen_city_population_seeds` (open) — city population in seeds
- [ ] `brgen_art_ad_banner` (open) — minimal art-directed sponsored banner
- [ ] `messenger_webrtc_calls` (open) — messenger voice and video calls (WebRTC)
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

## Operator-dependent acceptance

These require the named environment, evidence or operator decision; do not manufacture acceptance.

- [ ] `brgen_first_screen_in_chrome` — browser
- [ ] `tenant_isolation_live` — browser
- [ ] `messenger_journey_in_a_browser` — browser
- [ ] `payments_in_provider_staging` — provider
- [ ] `pwa_on_real_devices` — device
- [ ] `city_registry_matches_dns_and_tls` — registrar
- [ ] `journeys_in_all_three_apps` — browser
- [ ] `amber_dashboard_geometry` — browser
- [ ] `human_accessibility_participant_review` — rights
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

- [ ] Render-dependent council rows — the redesign table's rows 1 (front-page
  and 2 (artist and release pages) need rendered review against current
  contract and HTML/PDF parity before acceptance.
- [ ] MN-101 — Remove nested containers.
- [ ] MN-102 — Consistent radii.
- [ ] MN-103 — Four-pixel spacing.
- [ ] MN-104 — Optical alignment.
- [ ] MN-105 — Icon stroke weights.
- [ ] MN-106 — Remove separators.
- [ ] MN-107 — Neutral contrast. First rendered measurement landed 2026-12-20: `master capture` crawled amber (14 route shapes) and brgen (60 route shapes, bounded) in all four viewports and computed WCAG contrast for 22,088 text elements. Two defects confirmed and repaired with before/after probes: brgen's playlist stage tracked the theme's ink against its theme-blind glass, rendering the tunnel nav at contrast 1.0 in light (invisible); the stage now wears the dark-glass idiom's ink in every theme and the same probe reads 18.26. Amber's mannequin captions cited the dark scheme's secondary (#a3a3a3) on the white media ground at 2.52; the new `--on-media-muted` token pairs with `--on-media` like the tokens file already pairs the ground, and the probe reads 8.45. Remaining measured candidates, each owned by a token or an accent the accent map law protects: brgen channel names 3.32 (28 elements, 20.3px/600 accent ink #6b7fd7 on #f2f2f2), store shortcut wells 4.06 (26), deal-card meta 4.18–4.44 (33, 13px), bol cart links 3.44 (2, 14px/600 #2563eb on #16181c). A 4.5 floor is applied to text under 24px without 700 weight; large bold prices (bol 3.18–3.76 at 24–32px/700–800) pass their 3.0 floor.
- [ ] MN-108 — Heading hierarchy.
- [ ] MN-109 — Remove gratuitous shadows.
- [ ] MN-110 — Photo aspect ratios.
- [ ] MN-111 — Heading tracking.
- [ ] MN-112 — Body leading.
- [ ] MN-113 — Line lengths.
- [ ] MN-114 — Tabular numerals.
- [ ] MN-115 — Price typography.
- [ ] MN-116 — Reduce bold.
- [ ] MN-117 — Prevent heading orphans.
- [ ] MN-118 — Control baselines.
- [ ] MN-119 — Norwegian-English layouts.
- [ ] MN-120 — Remove unnecessary uppercase.
- [ ] MN-121 — Turbo scroll restoration.
- [ ] MN-122 — Prevent loading jumps.
- [ ] MN-123 — Skeleton dimensions.
- [ ] MN-124 — Focus visibility. [f819182](https://github.com/anon987654321/pub6/commit/f819182a8d57fb9a3919b548d5ca5ce697c174eb) fixed lost focus with a hidden or disabled first dot destination. Chromium 156 rendered the shared partial with fixture links at 320, 390 and 1024 px. Enter focused the first available link with a solid outline and Escape restored the trigger in all six cases. Link heights were 48 px with 20 px horizontal padding (MN-128). Other surfaces remain open.
- [ ] MN-128 — 44-pixel targets. Measured 2026-12-20 across the same capture set: every `<a>`/`<button>` the crawl saw at or above 44px tall except 1,852 instances of 17 selectors — inline prose links (20–22px), amber footer links (35px) and page-header title links. Buttons' inner label spans are not the target: the padded control around them meets the floor. The remaining instances are prose-adjacent targets, where the 44px floor competes with the reading line; a per-surface pass decides each.
- [ ] MN-131 — Reduce author metadata.
- [ ] MN-132 — Photo cropping.
- [ ] MN-133 — Vote placement.
- [ ] MN-134 — Preserve feed position.
- [ ] MN-135 — Subtle new-post distinction.
- [ ] MN-136 — Empty following feed.
- [ ] MN-137 — Reduce repeated recommendations.
- [ ] MN-138 — Explain local relevance.
- [ ] MN-140 — Recognisable sponsored posts.
- [ ] MN-141 — Product image consistency.
- [ ] MN-142 — Total prices.
- [ ] MN-143 — Used versus new.
- [ ] MN-144 — Seller reliability.
- [ ] MN-145 — Expired listings.
- [ ] MN-146 — Duplicate affiliate products.
- [ ] MN-147 — Remove unavailable products.
- [ ] MN-148 — Discount calculations.
- [ ] MN-149 — Preserve search filters.
- [ ] MN-150 — Transparent sponsored ranking.
- [ ] MN-151 — Delivery versus collection.
- [ ] MN-152 — Estimated versus confirmed times.
- [ ] MN-153 — Closing during checkout.
- [ ] MN-154 — Dietary filters.
- [ ] MN-155 — Preserve cart.
- [ ] MN-156 — Minimum orders.
- [ ] MN-157 — Fees before checkout.
- [ ] MN-158 — Duplicate restaurants.
- [ ] MN-159 — Unavailable menu items.
- [ ] MN-160 — Wolt versus native orders.
- [ ] MN-161 — Profile framing.
- [ ] MN-162 — Reduce intrusive prompts.
- [ ] MN-163 — Visibility settings.
- [ ] MN-164 — Accessible reporting.
- [ ] MN-165 — Prevent accidental actions.
- [ ] MN-166 — Empty matches.
- [ ] MN-167 — Accessible swipes.
- [ ] MN-168 — Label paid boosts.
- [ ] MN-169 — Reduce repeated profiles.
- [ ] MN-170 — Protect precise location.
- [ ] MN-171 — Radio tunnel transitions.
- [ ] MN-172 — Continuous playback.
- [ ] MN-173 — Shared player state.
- [ ] MN-174 — Track title overflow.
- [ ] MN-175 — Volume transitions.
- [ ] MN-176 — Suspend inactive visualisers.
- [ ] MN-177 — Fullscreen exit.
- [ ] MN-178 — Unavailable streams.
- [ ] MN-179 — Artist attribution.
- [ ] MN-180 — Reduce player noise.
- [ ] MN-181 — Unread position.
- [ ] MN-182 — Duplicate messages.
- [ ] MN-183 — Typing flicker.
- [ ] MN-184 — Failed versus pending messages.
- [ ] MN-185 — Attachment previews.
- [ ] MN-186 — Cluster map markers.
- [ ] MN-187 — Preserve zoom.
- [ ] MN-188 — Avoid map reinitialisation.
- [ ] MN-189 — Map keyboard navigation.
- [ ] MN-190 — Shared place identities.
- [ ] MN-191 — Discoverable camera.
- [ ] MN-193 — Photo orientation.
- [ ] MN-194 — Garment segmentation.
- [ ] MN-195 — Garment proportions.
- [ ] MN-196 — Wardrobe crops.
- [ ] MN-197 — Duplicate suggestions.
- [ ] MN-198 — Colour confidence.
- [ ] MN-199 — Explain compatibility.
- [ ] MN-200 — Owned versus affiliate garments.
- [ ] MN-201 — Mannequin proportions.
- [ ] MN-202 — Simplify silhouette.
- [ ] MN-203 — Garment alignment.
- [ ] MN-204 — Garment flicker.
- [ ] MN-207 — Speech-motion synchronisation.
- [ ] MN-208 — Editorial collages.
- [ ] MN-209 — White photographic backgrounds.
- [ ] MN-210 — Reduce branding competition.
- [ ] MN-211 — N+1 queries.
- [ ] MN-212 — Repeated tenant lookups.
- [ ] MN-213 — Fragment cache effectiveness.
- [ ] MN-214 — Redundant Stimulus initialisation.
- [ ] MN-215 — Unnecessary DOM replacement.
- [ ] MN-216 — Sized image variants.
- [ ] MN-217 — Defer media.
- [ ] MN-218 — Mobile layout shift.
- [ ] MN-220 — Stale release assets.

## OPENBSD

# OPENBSD backlog

Baseline: [`4dc75b0`](https://github.com/anon987654321/pub6/commit/4dc75b06d86b7873b548b9a19de10306babb4d23), 2026-12-13. Governed by [MASTER constitution](MASTER/constitution.yml). This file owns the OPENBSD entries moved from the [original execution index](https://github.com/anon987654321/pub6/blob/4dc75b06d86b7873b548b9a19de10306babb4d23/MASTER/TODO.md); [MASTER/TODO.md](MASTER/TODO.md) retains cross-tree orchestration, historical receipts and the complete cosmetic inventory. Existing source and feature ledgers remain authoritative. Open items may be partial, evidence-only, blocked or awaiting a decision. No new runtime test or deployment is claimed here.

<!-- agent-execution-index -->
**Execute, do not re-plan.** Read the constitution and applicable AGENTS.md; this index does not override them. Start with offline mirror/configuration consistency and focused MASTER OpenBSD contract tests. Run `ruby MASTER/bin/master check OPENBSD`. Native parser and live host acceptance are separate; do not deploy, restart services, alter DNS or run repairs on vm23 without the existing authorization and host gates.

1. Pull current main; inspect the selected unchecked row and its canonical owner. Prefer ready prerequisites, then small independent tasks. Historical receipts are context, not current proof.
2. Locate source and tests before editing. Define one observable acceptance condition; if already implemented, verify instead of rewriting. Reconcile duplicates at their owner.
3. Make the smallest coherent change. Run focused tests, then applicable integration checks. Record revision, command, result and remaining evidence gap. A skipped or unavailable test is not PASS.
4. Close only verified rows; preserve unresolved evidence and existing gates. If blocked, record the exact missing prerequisite and immediately select another ready row. Do not stop after a fixed number of tasks.
5. Reconcile upstream changes before publishing under existing authority. Never force-push, overwrite another agent's work or weaken a gate to obtain PASS.

For context economy, find unchecked rows with `git grep -n -F -- '- [ ]' OPENBSD/TODO.md` from the repository root. Read only the relevant section and its evidence first. Do not copy the backlog into a second queue.

<!-- /agent-execution-index -->

## Current priorities

Weekly health source now checks the live city network and application inventory via `MASTER/tools/openbsd/weekly_health.rb`. Before installation, compare the installed script, checkout path, interpreter and schedule on vm23. Record live responses separately. No installation or host check is claimed.

Current source review: `0b6f6157` on `main`, 2026-12-18. Offline on hosted Linux (dash 0.5.x, bash 5.2, Ruby 3.4.13): `check OPENBSD` PASS, 0 findings across 72 measured files. First Linux parse receipt for the mirror: every `/bin/sh`-shebang script passes `sh -n` under dash (stricter than OpenBSD pdksh for POSIX form); every `/bin/ksh`-shebang script passes a bash `posix`+`extglob` approximate parse; no ksh-family shell exists on this host, so the authoritative `ksh -n` receipt remains the Darwin one at `8a14f414`. Historical baseline and receipts below retain their original scope. No native runtime or live acceptance is established by this source review.

1. PRs [#81](https://github.com/anon987654321/pub6/pull/81) and [#82](https://github.com/anon987654321/pub6/pull/82) are merged. Uptime inventory, relayd failure propagation and bounded exact-revision off-host verification have source repairs. `b628eb0` also recognizes installed relayd match routes. Prove native parsers, guarded configuration admission, ownership, signed-zone preservation, serial locks, failure rollback and safe interrupted-release recovery.
2. Recheck the fourteen active Slave-DNS domains against [RAILS/apps.yml](RAILS/apps.yml): primary and secondary SOA/NS, transfer parity, delegation, DS/DNSKEY chains and TLS. Temporary unsigned admission is not a DNSSEC PASS. Registrar/secondary failures require external confirmation; do not mutate dormant domains or rotate keys as a permission fix.
3. Verify pf, httpd, ACME, relayd, NSD, SMTPD and unprivileged rc.d routing together; inspect WebSocket forwarding, liveness/readiness, runtime bundle and asset identity, and rollback of the exact revision. Preserve host-only secrets and live crontab state.
4. Reconcile legacy environment keys and helper paths, including the old Rails-root references; migrate consumers together with off-host tests and a compatible installed-host cutover. Check watchdog, resource guard, alert relay and crontab integration.
5. Rehearse backup and clean-host restoration off-host. Release only with authorized exact-revision evidence, strict host-key identity, resource admission and serial execution. No repair, scan, test, dependency installation or build on vm23. Live production acceptance is unproved.
6. Finish cosmetic inventory 241–260 and relevant shared root/documentation work without altering native configuration semantics. [Host README](OPENBSD/README.md) owns architecture and operational facts.
7. Verify live playlist aliases after a separately authorized rollout. [6ced2d2](https://github.com/anon987654321/pub6/commit/6ced2d2348759fdd3f28d24af237bb29d681a075) adds ten playlist A records, advances their unsigned source SOAs, extends ten ACME SAN sets and adds twenty relay routes. All eleven cities retain radio. The new registry check failed on oshlo.no before the edit and passed 136 assertions afterwards. Domain alignment checked 68 registry entries with no failures, errors or unchecked results. Fourteen ingress tests passed 188 assertions. The separate full-tree token scan lacked a complete tracked checkout. Native syntax, signed zones, secondary propagation, issued certificates and live HTTPS still need verification. Publish DNS before requesting certificates.

## Historical proposal acceptance

These are migrated open acceptance entries; the detailed historical proposal descriptions and receipts remain in MASTER/TODO.md.

- [ ] Complete the still-unproved parts of #32 in the existing OPENBSD installer, checks and recovery path.

## Implementation and acceptance

At `8a14f414`, `ruby MASTER/bin/master check OPENBSD` exited 0 with zero findings across 72 measured files. On Darwin, `sh -n` and `ksh -n` parsed all 30 mirror files with `/bin/sh` or `/bin/ksh` shebangs with zero failures. The local ksh emitted style warnings. Native OpenBSD and installed-host acceptance remain open.

Migrated open implementation and evidence requirements.

- [ ] /fix OPENBSD: Migrate the legacy Rails-root environment key and path
  across service, deployer and design-tool consumers. At `8a14f414`, the key
  remains in the Brgen web service, three job services, `RAILS/_sync.sh` and
  the MASTER design-tool fallback. The historical `vps_ci.sh` is absent from
  the checkout. Inventory: revision `9054d7d`. The
  contract test and `MASTER/tools/rails/operator/ci_guard.rb` it named left
  the tree in the 2026-12-08 minimal cut. Establish
  which MASTER paths the VPS vendors before migration. The three stylesheet
  traversals now use `EngineRoots.app_stylesheet_paths` in RAILS; source-reading
  Brgen tests use their owning checkout, not old per-app mirrors. Legacy
  production service flags and installed helper paths require a separate
  compatible cutover. At `49a5483`, all three old traversals and their shared
  replacement select exactly 79 stylesheets. The engine layout, checkout
  selection and fallback tests pass (11 runs, 874 assertions); the design
  projection, rhythm and fallback checks pass. App-level Rails tests and
  installed-host compatibility remain unverified.

## Convergence and evidence

Migrated workstream entries retain their identifiers and historical wording. Reconcile them against live owners; an entry is not proof of a defect.

- [ ] `ops_alert_channel` — Heartbeat FAILs leave the box through one operator-owned relay with an allowlisted endpoint and a secret held outside the tree, instead of relying on the operator looking

- [ ] `openbsd_appliance` — vm23 deploy, restore, DNS, TLS and resource proof

- [ ] `recovery` — Off-host backup and clean-host restore

- [ ] `openbsd_runner_acceptance` — Updated full OpenBSD runner and native proof on the supported host

## Operator-dependent acceptance

These require the named environment, evidence or operator decision; do not manufacture acceptance.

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

## STUDIO

# STUDIO backlog

Baseline: [`4dc75b0`](https://github.com/anon987654321/pub6/commit/4dc75b06d86b7873b548b9a19de10306babb4d23), 2026-12-13. Governed by [MASTER constitution](MASTER/constitution.yml). This file owns the STUDIO entries moved from the [original execution index](https://github.com/anon987654321/pub6/blob/4dc75b06d86b7873b548b9a19de10306babb4d23/MASTER/TODO.md); [MASTER/TODO.md](MASTER/TODO.md) retains cross-tree orchestration, historical receipts and the complete cosmetic inventory. Existing source and feature ledgers remain authoritative. Open items may be partial, evidence-only, blocked or awaiting a decision. No new runtime test or deployment is claimed here.

<!-- agent-execution-index -->
**Execute, do not re-plan.** Read the constitution and applicable AGENTS.md; this index does not override them. Start with the affected renderer, sequencer or pipeline and its nearest tests. Run `ruby MASTER/bin/master check STUDIO`; use deterministic render/replay evidence before listening or visual acceptance. Preserve original media and engines until replacement is verified. Do not incur provider charges or use private material without the existing gates.

1. Pull current main; inspect the selected unchecked row and its canonical owner. Prefer ready prerequisites, then small independent tasks. Historical receipts are context, not current proof.
2. Locate source and tests before editing. Define one observable acceptance condition; if already implemented, verify instead of rewriting. Reconcile duplicates at their owner.
3. Make the smallest coherent change. Run focused tests, then applicable integration checks. Record revision, command, result and remaining evidence gap. A skipped or unavailable test is not PASS.
4. Close only verified rows; preserve unresolved evidence and existing gates. If blocked, record the exact missing prerequisite and immediately select another ready row. Do not stop after a fixed number of tasks.
5. Reconcile upstream changes before publishing under existing authority. Never force-push, overwrite another agent's work or weaken a gate to obtain PASS.

For context economy, find unchecked rows with `git grep -n -F -- '- [ ]' STUDIO/TODO.md` from the repository root. Read only the relevant section and its evidence first. Do not copy the backlog into a second queue.

<!-- /agent-execution-index -->

## Current priorities

Current source review: `d9b741e7` on `main`, 2026-12-18. Offline on hosted Linux, Ruby 3.4.13: `check STUDIO` went from 15–20 ruby_long_method findings to 0 findings (INCONCLUSIVE from 70 unmeasured binary/oversized media files); the extraction split dilla CLI dispatch and the concrete render pipeline, repligen chain/client/promo, selfie evaluate/idea_picture/quality/selfie_series and the merethe LoRA prepare script. Dilla suites green (10 files, e.g. dilla_test 86 runs/1988 assertions, trym_defaults 60/827), postpro green except the pre-existing missing-libvips environment failures identical on the parent revision, repligen green except the same libvips load in chain_test, selfie green except the same libvips load in three suites and one idea_picture/lora_training case identical on the parent revision. Historical baseline and receipts below retain their original scope. No native runtime, listening or paid-provider acceptance is established by this source review.

1. PR [#81](https://github.com/anon987654321/pub6/pull/81) is merged: Dilla v2 input validation and no-overwrite publication landed. `dilla/engine_v2.rb` remains additive; preserve the original renderer. The [Dilla v2 render smoke test](dilla/README.md#dilla-v2-render-smoke-test) passed for all 14 progressions. Compare engines by ear, record listening evidence, and cover render/replay and catalogue discovery before consolidation.
2. Verify TRYM3000, timing, chord source tiers, dynamics, sequencing, instruments, analog texture and mobile install. Keep generated studies distinct from recovered material; require rights-cleared samples, provenance and actual audition. Verify the Rails playlist integration with authorized audio rather than inventing playable links.
3. Verify selfie subject consent, source rights, training prerequisites, valid credentials and explicit spend admission. Prior provider authorization failed; no training or spend followed. Do not relax dataset quality/consent gates or expose private datasets. Test action-specific consent, provider failure/retry, sidecars and likeness review.
   Current exact-source receipt, 2026-12-20: [`541956c`](https://github.com/anon987654321/pub6/commit/541956c0bc22e380ab4eb135250df2ba38aaa0c8)
   records 210 runs / 862 assertions across consent, approval decay,
   provenance, spend, gallery, review, training, CLI, IdeaPicture and
   SelfieSeries paths. No provider request or paid action ran; training without
   spend admission stayed blocked and completed training stayed
   `TRAINED_NEEDS_LIKENESS_REVIEW`. Real subject consent, private media and
   human likeness/publication review remain INCONCLUSIVE.
4. Prove postpro and film pipeline identity, libvips output parity, grade restraint, soundtrack length/hash, contact-sheet comparison, gallery accessibility and independent editorial review. Measurements are not aesthetic acceptance.
5. At `6c16f37`, suite receipts reported Dilla 171/2314, selfie 299/1340, postpro 67/251, repligen 142/878; one existing skip and 136 advisory BOUNDED_LOAD leads remained. Recheck current source with scoped per-file review; no mass-refactor, no production processing. Preserve all approved takes and atomic export semantics.
6. Complete cosmetic inventory 261–280. Keep historical media provenance, rights evidence and model catalogue at their natural owners. The pipeline READMEs ([dilla](dilla/README.md), [postpro](postpro/README.md), [repligen](repligen/README.md), [selfie](selfie/README.md)) are the owners of their own guidance.
7. [x] Restored `dilla/test/trym_defaults_test.rb` from `7343c537^` with the stale swing/pocket assertions rewritten against the current retune: the hard-coded lane map became the `DILLA_LANE_SWING.default` entry plus the `dilla_classic` override table, and `noteTime` now routes swing through `DILLA_LANE_Q` soft quantization before the `Math.max(0, …)` clamp. The offline-export test pins the sample-path clamp `Math.max(0,time+swingOffsetSeconds(…))`. Receipt: 65 runs, 853 assertions, 0 failures, 0 errors, 0 skips on user-space Ruby 3.4.13, with the whole dilla lane green (`test_soundfont_test.rb` 9 runs after fluidsynth 2.4.4 and a GeneralUser-GS.sf2 cache bank were provisioned in the sandbox; SHA-256 `9575028c7a1f589f5770fccc8cff2734566af40cd26ed836944e9a5152688cfe`). Listening and catalogue acceptance remain open.

## Historical proposal acceptance

These are migrated open acceptance entries; the detailed historical proposal descriptions and receipts remain in MASTER/TODO.md.

- [ ] Complete the still-unproved parts of #33 in the existing STUDIO consent, provenance, catalogue and render paths.

## Implementation and acceptance

At `8a14f414`, `ruby STUDIO/dilla/test/dilla_v2_test.rb` exited 0 with 5 tests, 56 assertions and no failures, errors or skips. Listening and catalogue acceptance remain open.

The local `rake check test` run started at `8a14f414` exited 0 with 58 test files and one reported skip. The checkout advanced during the run, so this result cannot serve as an exact-revision receipt.

Migrated open implementation and evidence requirements.

## Convergence and evidence

Migrated workstream entries retain their identifiers and historical wording. Reconcile them against live owners; an entry is not proof of a defect.

- [ ] `studio_provenance` — Media provenance through every generation stage

- [ ] `media_effects` — Ruby-native analog audio and image processing

- [ ] `dilla_music` — Musical quality, authenticity and listening decisions

- [ ] `studio_current_revision_acceptance` — Full STUDIO check, Dilla and LoRA focused suites on the current supported runtime

## Capability leads

Picked/open are historical labels, not permission to build an aspirational feature. Reconcile overlaps with the canonical active and horizon ledgers.

- [ ] `dilla_corpus_depth` (picked) — Donuts sample credits are sourced and timing/form/lineage are recorded; note-by-note chord arrays still require listening

- [ ] `repository_visibility_and_history_containment` — rights

- [ ] `wenche_subject_consent` — rights

- [ ] `lora_source_refresh_and_paid_training` — provider

- [ ] `private_media_and_history` — rights

- [ ] `person_renders_and_duet_video` — material

- [ ] `dilla_by_ear` — ears

- [ ] `dilla_soundfont_lane` — environment: `test/test_soundfont_test.rb` needs `fluidsynth` and a General MIDI bank

- [ ] `reference_workflow_with_a_real_link` — ears

- [ ] `lora_route_end_to_end` — provider

- [ ] `paid_media_cost_proof` — provider

## BIZ

# BIZ backlog

Baseline: [`4dc75b0`](https://github.com/anon987654321/pub6/commit/4dc75b06d86b7873b548b9a19de10306babb4d23), 2026-12-13. Governed by [MASTER constitution](MASTER/constitution.yml). This file owns the BIZ entries moved from the [original execution index](https://github.com/anon987654321/pub6/blob/4dc75b06d86b7873b548b9a19de10306babb4d23/MASTER/TODO.md); [MASTER/TODO.md](MASTER/TODO.md) retains cross-tree orchestration, historical receipts and the complete cosmetic inventory. Existing source and feature ledgers remain authoritative. Open items may be partial, evidence-only, blocked or awaiting a decision. No new runtime test or deployment is claimed here.

<!-- agent-execution-index -->
**Execute, do not re-plan.** Read the constitution and applicable AGENTS.md; this index does not override them. Start with the affected plan and its canonical source. Run `ruby BIZ/verify.rb` and `ruby BIZ/verify.rb --compare` where applicable, then `ruby MASTER/bin/master check BIZ`. Verify arithmetic, units, assumptions and source references; rendered document acceptance and external legal, financial or scientific validation remain separate.

1. Pull current main; inspect the selected unchecked row and its canonical owner. Prefer ready prerequisites, then small independent tasks. Historical receipts are context, not current proof.
2. Locate source and tests before editing. Define one observable acceptance condition; if already implemented, verify instead of rewriting. Reconcile duplicates at their owner.
3. Make the smallest coherent change. Run focused tests, then applicable integration checks. Record revision, command, result and remaining evidence gap. A skipped or unavailable test is not PASS.
4. Close only verified rows; preserve unresolved evidence and existing gates. If blocked, record the exact missing prerequisite and immediately select another ready row. Do not stop after a fixed number of tasks.
5. Reconcile upstream changes before publishing under existing authority. Never force-push, overwrite another agent's work or weaken a gate to obtain PASS.

For context economy, find unchecked rows with `git grep -n -F -- '- [ ]' BIZ/TODO.md` from the repository root. Read only the relevant section and its evidence first. Do not copy the backlog into a second queue.

<!-- /agent-execution-index -->

## Current priorities

Current source review: `0b6f6157` on `main`, 2026-12-18. Offline on hosted Linux, Ruby 3.4.13: `ruby BIZ/verify.rb` PASS on all 8 document pairs and `--compare` PASS with lexical overlap recorded for the three plans (2110–2500 matched words per pair); `BizVerify` now also verifies the propulsion claim register structurally and resolves all 3 claim sources in this checkout (`claim register: 3 claims; adversarial findings retained; sources resolve`), with nine failure variants covered in MASTER/test/test_biz_verify.rb; `check BIZ` INCONCLUSIVE, 0 findings, 8 unmeasured binaries. Historical baseline and receipts below retain their original scope. No visual, financial or scientific acceptance is established by this source review.

1. PR [#81](https://github.com/anon987654321/pub6/pull/81) is merged, including budget-parser fixes. The space-ship budget tables landed at `4dc75b0`; recheck every HTML/PDF pair, result and liquidity periods, allocation/funding totals, currency and units. The forecast is not verified revenue or approved funding.
2. Review the four current plans: [Fetat](fetat.html), [parametric shoes](parametric_shoes.html), [self-constructing hospital](self_constructing_hospital.html) and [self-constructing space ship](self_constructing_space_ship.html). Check assumptions, customer and partner need, evidence, finance, legal scope, regulatory gates and stop conditions. No funding submission, experimental authorization or spend follows from this backlog.
3. Run the existing [verify.rb](verify.rb) on all document and template pairs; review HTML and printed PDF visually and for accessibility, text extraction, order, numbers and source parity. Lexical overlap is not visual or semantic proof. Keep both editions coherent and preserve legal and financial meaning.
4. Qualify separate document family profiles under [__templates](__templates/); use the existing verifier and owner rather than a parallel build registry. Preserve template evidence and historical claims. Apply cosmetic inventory 281–300 and relevant editorial work to actual printed output.
5. Reconcile [propulsion_claims.json](propulsion_claims.json) and working-source provenance. Separate hypothesis, consistency, observation, replication and qualified acceptance; retain contrary/null results. Do not claim demonstrated propulsion, medical benefit or manufacturing readiness without independent evidence. Obtain appropriate scientific/legal/financial review.

At `8a14f414`, `ruby BIZ/verify.rb` exited 0 for all eight HTML/PDF pairs. It checked financing, allocation, result and liquidity arithmetic for the parametric shoes, hospital and space ship plans. Printed layout, accessibility, semantic parity and funding assumptions still need review.

## Historical proposal acceptance

These are migrated open acceptance entries; the detailed historical proposal descriptions and receipts remain in MASTER/TODO.md.

- [ ] Complete the still-unproved parts of #34 in the existing BIZ research, source, build and verification owners.

## Implementation and acceptance

Migrated open implementation and evidence requirements.

- [ ] Verify BIZ document-specific composition, print output and accessibility.

  Source-level accessibility repair, 2026-12-21:
  [`e7978e4`](https://github.com/anon987654321/pub6/commit/e7978e4a831b1463caa3cde6d05d2d444b9077ce)
  makes the document verifier reject raster images without an explicit `alt`
  attribute and inline SVG figures that are neither hidden nor exposed as a
  named image. The verifier suite passed at 28 runs / 171 assertions; all
  current HTML sources satisfy the new contract. The local checkout lacks the
  eight tagged PDFs, so print comparison remained **INCONCLUSIVE** and this row
  remains open for PDF and screen-reader acceptance.

  Follow-up [`31bdbba`](https://github.com/anon987654321/pub6/commit/31bdbba45b0adb8b28901f7ade3c10d3cdbaa3aa)
  adds an explicit column scope to all 68 table headers in the shoes, hospital
  and spacecraft plans and makes the verifier reject an unscoped header. The
  expanded suite passed at 29 runs / 175 assertions. PDF and assistive-
  technology acceptance remain open.

  Follow-up [`5b0ee73`](https://github.com/anon987654321/pub6/commit/5b0ee739411060847e5008462da5edb779c24c09)
  names the one anonymous published data table and rejects any future table
  without a non-empty caption or ARIA name. The suite passed at 30 runs / 179
  assertions; print and screen-reader acceptance remain open.

## Research and feasibility

Existing research requirements, not experimental or spending authorization.

- [ ] Investigate established non-chemical momentum exchange separately from speculative metric, vacuum and reactionless claims. Require conservation-law accounting, unresolved-physics disclosure and independent review; no asserted thrust, transmedium capability or flight readiness without evidence.

  Electric propulsion transfers momentum to expelled propellant and draws energy from the electrical power supply. Solar sails exchange momentum with sunlight, and electrodynamic tethers interact with their orbital environment. Evaluate each concept against its actual momentum exchange and operating environment. The claim register records an EMDrive null result, with independent review still open. [NASA in-space propulsion survey](https://www.nasa.gov/smallsat-institute/sst-soa/in-space_propulsion/)

- [ ] Research benign physical embodiment, materials qualification, digital twins, process traceability and non-flight prototypes, with explicit interface, energy, environmental and safety constraints. Compare conventional manufacture with additive processes; no claim of complete self-replication.

- [ ] Scope BIZ feasibility and business case by customer need, qualified partners, regulatory/safety review, costs, stop conditions and evidence gates. No hardware procurement, powered flight, deep-water operation or funding submission is authorized by this entry.

## Convergence and evidence

Migrated workstream entries retain their identifiers and historical wording. Reconcile them against live owners; an entry is not proof of a defect.

- [ ] `biz_document_family_pipeline` — Distinct business plan, funding, legal, corporate and financial document profiles publish as coherent HTML/PDF pairs

## Operator-dependent acceptance

These require the named environment, evidence or operator decision; do not manufacture acceptance.

- [ ] `biz_template_preserve_first` — material

### Offline print and narrow-screen review, 20 December 2026

[68494ce](https://github.com/anon987654321/pub6/commit/68494ce18462de7fb53eed23980319916f0d5cc6) corrected horizontal overflow in the shoes, hospital and spacecraft plans. At 390 px the pages had measured 446, 444 and 429 px. Chromium 156 with external requests blocked found no page overflow at 320, 360, 375, 390, 412, 430, 640, 768, 769, 1024 or 1280 px after the change.

Regenerated all eight tagged PDFs locally from the HTML with CSS page sizes. The three edited plans retained identical before/after `pdftotext -layout` output. `ruby BIZ/verify.rb --compare` passed eight pairs. Verifier tests passed 26 cases and 162 assertions. Remote fonts, visual reading order, screen-reader navigation, editorial and financial acceptance remain open. No PDF was committed.
