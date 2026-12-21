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

GLM per-pass critique wiring, 2026-12-17, offline hosted Linux, user-space Ruby 3.4.13. `/fix` no longer reserves semantic, perceptual and council critique for the closing verdict: every pass that produced writes now closes with the three critiques while revision budget remains. `Council.review_patch` ballots (with the advisory persona roster) run each write pass `required: true`; a recorded rejection returns as `@council_feedback` revision data for the next pass and flags its files for repair ordering beside detector findings; a perceptual `FAIL` from `Perception.review_pages` feeds the existing visual-rejection plumbing mid-mission; absent reviewers are recorded as visible `council_stage` gaps or logged view gaps, never silent skips. The closing review skips re-reviewing an identical already-accepted patch digest (no vote polling on unchanged bytes), and recorded critique objections stay visible in the verdict reason when a mechanical floor fails first. Mechanical detectors remain seeds and the constitutional floor — unchanged gates, shifted emphasis. The council publishes chat logs: every specialist ballot and persona roster stage records the verbatim exchange — model label, system prompt, the full user prompt including the reviewed diff, and the raw reply — inside the `council_patch` and `council_stage` receipts, streams in the `council0` receipt line, and replays through `master council-report`'s new `chats` section; interrupted and stale reviews keep their completed exchanges, and a review where no ballot completed records no vote or chat keys at all. Evidence: full MASTER suite green, 1120 runs and 11181 assertions across all 67 test files (`test_council` asserts the published exchange against the recorded requests, including the interrupted-review absence contract; `test_council_report` replays the `chats` section for ballots and roster stages); `check MASTER` PASS 0 findings across 195 measured files after the detector flagged and a method split repaired a 29-line test helper. No live local model or multimodel inference ran; scripted providers prove the loop plumbing only. The sandbox installed zsh, ksh and chromium to clear environment-only test reds and enable real browser-backed system lanes.

Three relayed mandates landed and receipted, 2026-12-19, on MASTER after `73bb495a`: the reconciliation lives in [COUNCIL_LOGS/design_methodology_internalisation_glm_20261219.md](COUNCIL_LOGS/design_methodology_internalisation_glm_20261219.md). The 16 cognitive-architecture items are resolved — fifteen native strategies in `lib/master/reasoning.rb` under explicit call budgets with per-step receipts (`test/test_reasoning.rb`, 28 runs), one carried (ReAct to `Agent`); the registry's `deterministic` entry is the zero-model-call path over the verified laws/checks suite. The design methodology is internalised through constitution v1.6.14 (COGNITIVE_ECONOMY, CONTEXTUAL_DENSITY, CALM_TECHNOLOGY, INTERACTION_CONTINUITY, PRODUCT_CHARACTER, the five-candidate AESTHETIC_CONVERGENCE ladder, three deterministic detectors with good/bad fixtures, `data/law_evidence.yml` rows) and product intent through the `apps.yml` product_intent block; no parallel design file was created. Two residuals stay open on external input: (1) per-theme reconciliation of the nineteen collapsed checklist groups needs the expanded checklist text before it can be recorded; (2) the design council's render-dependent rows (its table rows 1, 10–14, 17–19) remain INCONCLUSIVE under the source-never-proves-pixels rule and are tracked in the [RAILS backlog](../RAILS/TODO.md#design-council-follow-ups-at-1eaa737a). Sandbox suite triage and repairs at `ffcc808c`, user-space Ruby 3.4.5 (umask 002, no sudo, no system packages): the first full run exposed 23 reds and every one is now accounted. Two were genuine and are repaired in-tree: the budget test's stale root allowlist against the deliberate `MAP.md` (c72d7d6a) and `mov.rb` (95f3b932) entries; and the `master_source` fixture, whose `mkdir_p` inherited the caller's umask and created exactly the directories `check_directory!` correctly refuses under umask 002 — the fixture now pins umask 022 so it tests the check, not the caller's shell (the product check is untouched; 14 runs, 169 assertions, 0 failures). Provisioning webrick as a gem cleared the browser-file error, whose browser-dependent tests now skip cleanly. The remaining 13 reds are provision-gated: 7 need libvips (`test_rails_capture`), 5 need zsh (`test_tools`, `test_tool_gates`), 1 needs ferrum (`test_probe`); system packages require sudo this sandbox does not have. The 13 skips are likewise environment-gated and identified: 6 `test_browser` (lightpanda binary), 2 `test_parser_binding` (libxml2 builds), 2 `test_biz_verify`, 2 `test_maintenance_coordination` (direct HTTP), 1 `test_visual_candidates` (rendered pixel compare). Full sandbox provisioning then cleared even those, with no sudo: Debian dependency closures (libvips42, zsh, ksh93 and their transitives) resolved from the trixie Packages index and extracted with dpkg -x into /tmp — system libc excluded so LD_LIBRARY_PATH cannot shadow it — static Chrome for Testing 159 on PATH, and the rubygems set (vips, ruby-vips 2.3.0, ferrum, nokogiri; the bare `vips` gem 8.15.1 cannot set pngsave's flags-typed `filter: :all`). Receipt at main after `9c48a068`: `rake verify` exits 0 in-sandbox — `master agent-contracts --check`, dogfood `master check MASTER` PASS 0 findings across 242 measured files, the suite 1286 runs / 15193 assertions / 0 failures / 0 errors / 0 skips, boot smoke green. The verify gate earned its keep: it flagged four ruby_long_method findings (BOUNDED_LOAD, threshold 25 body lines) invisible to the test suite — one inherited from the model_probe backoff commit, three in reasoning.rb. Upstream repaired them at `d2657816` (registry entries through `native_entry`, `tot_branches` plus `score_thoughts`, `got_merge_round`, `log_failed_attempt`); this session had converged on the same four seams independently, and after the upstream fix landed its version was kept — foreign work is preserved, not duplicated. This receipt proves the sandbox gate over that repair; the off-host lane's exact-revision receipt remains its own receipt class.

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
- [ ] Consolidate admission, execution and judgment in one kernel. Preserve the terminal, browser and voice contracts.
- [ ] Extend the repair journal to all mission types: durable phase handoffs, interruption recovery, provider admission and bounded convergence without repeated operator intervention.
- [ ] Unite model routing across conversation, repair and council without weakening disclosure policy.
- [ ] Coordinate concurrent owners and compare-and-swap publication; reject conflicting writes, preserve foreign work and verify the integrated revision.
- [ ] Qualify the existing sandbox and local runtime automatically; reuse verified pinned tools without production builds or silent dependency drift.
- [ ] Bind proof to exact source, dependency closure, governing revision, environment and command; reuse only evidence whose inputs remain unchanged.
- [ ] Extend architectural survey and counterfactual repair in Scan and Fix: compare deletion, absorption, derivation, inversion, reuse and correction; prove behavior and reject unjustified growth.
- [ ] Measure provider input, output, cache and cost receipts per qualified outcome; remove repeated context without suppressing evidence or law coverage.
- [x] `council_readiness_admission` — council_admit wired into /fix high-risk gating (verified 2026-12-20: `Fix.high_risk_scope?` detects MASTER/constitution.yml, lib/, AGENTS.md, bin/, test/ paths; `Fix.council_consensus_ok?`/`CouncilReport.council_consensus_ok?` require >=2 KEEP and no REJECT per candidate; `run_mission` gates high-risk scopes on council consensus via `MASTER_FIX_COUNCIL_GATE=1`; `CouncilReport#find_receipt`, `#candidates_from_receipt`, `#candidate_admission` made public; `test_fix` 113/1038 passes including 6 new council/high_risk cases, `check MASTER` PASS 0 findings)
- [ ] Extend existing research and receipt owners for source-bound discoveries, negative results and self-critique; adopt only proven improvements and generalizable lessons.
- [ ] Reconcile historical backlog and current registries.
- [ ] Complete authorized Rails features and refinements.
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

## /fix MASTER open decisions

Tree-owned open entries are tracked in [OPENBSD](../OPENBSD/TODO.md); historical evidence remains here.

- [x] Verify typed syntax receipts on the current runtime. Off-host Ruby 3.3.8,
  revision `f9f83c6`: `test/test_agent.rb`, 38 runs, 311 assertions, no failures,
  errors or skips. Syntax receipts bind the final file hash and prove syntax
  only; /fix still requires the product suite for final PASS.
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
- [ ] Resolve #29 with truthful accessible media descriptions and rendered review; nonempty generated labels are not sufficient evidence.
- [x] Review remaining legacy-restoration PRs #13–16 for unique capabilities not retained in current owners, without wholesale restoration. (2026-12-17: #13's fix-loop discipline — pass budgets, chunk bounds, JSON-only roster replies, clean-scope pass-through, unreadable git state — is retained at its owners in stronger form, and its dilla/analog changes are superseded by the TRYM rewrite; #14–16 are empty branches with zero commits ahead of their bases. Nothing to restore; rejected and superseded diffs remain in GitHub history.)
- [x] Reconcile all PR dispositions against exact current revisions and close only with truthful evidence; retain rejected diffs in GitHub history. (2026-12-17: #112–115 reviewed, tested per suite and merged — receipts below and in the merge commits; #13–16 dispositioned above. No open PRs remain at this revision.)

### PR reconciliation, 2026-12-09

- Historical restore and screenshot branches: the current Rails-owned capture,
  MASTER perception, browser engines, reciprocal council and fixed
  verification paths supersede the former 1,500–2,100-path restorations.
  Preserve their screenshots and historical receipts in Git history, not a
  second active capture tree. The new capture checks reject production,
  missing isolation, wrong origin, HTTP errors and incomplete crawls;
  preserve stale evidence on incomplete runs. At `dcb2ab3` the six affected
  suites passed 75 tests / 539 assertions; live browser acceptance remains open.
- The old GLM JavaScript gateway has no admitted private/local execution
  proof and duplicates the current provider gateway and synthetic tool probe.
  Do not add an unbounded external SDK relay or certify its mocked syntax
  checks as live model acceptance.
- The STUDIO parity branch's historical archive and source images remain
  in Git history. Do not reintroduce the old subject tree or republish private
  training data. Current consent and likeness gates apply.

- STUDIO training packaging: `33ed12e`, private snapshot checked against
  the source digest; README excluded from hash and archive; symlink and
  changed-input regressions. Off-host Ruby 3.3.8: 23 training tests / 91
  assertions, 6 audio tests / 19 assertions, 15 profile tests / 86
  assertions after restoring owner-only checkout modes; no failures,
  errors or skips. No provider calls or media uploads. Existing audio and
  photographic craft implementations supersede the historical branch.
  Its replacement finals, source removals, demo and unapproved subject
  plans remain in history, not promoted; consent and editorial acceptance
  are still required.
- Three historical BIZ draft workflow branches preserve their evidence
  stubs, dated funding research and release checklist in Git history.
  Do not restore retired draft/build paths or treat old research as a
  current eligibility decision. The current verifier owns structural,
  arithmetic and editorial checks; claim-level evidence, legal and
  visual approval remain separate, as recorded under #34.

- Reconciled the December proposal branches into the existing #31–34/#40
  execution index, preserving their source in Git history rather than adding
  competing proposal files. The individual acceptance items remain open.
- Historical GLM RAILS run: `87d8db60`, checkout `99950e0`, exit 2;
  1,718 findings, 4,406 scoped files, no repairs. The complete log remains
  in the branch's history, not the active tree. This is not current evidence.
- Silent-rescue detection: `6292942`, 80 tests, 895 assertions, no failures,
  errors or skips; nested rescue modifiers, empty clauses and quoted examples.
  Existing lossless process capture and destructive-command tests supersede
  the old broad regex guard; do not truncate complete file reads or rewrite
  historical receipts with pattern-based redaction.

- Six additional branch tips reconciled: constitutional self-audit, generated
  digest, core README, corpus disclaimer, loop reliability and empty MASTER
  run. Existing owners retain stricter admitted-file writes; the added
  regression rejects an unadmitted sibling. The digest enumerates each
  governing law in order without substituting for the full prompt.
- Receipt inode guard (45ad4f7): isolated Ruby 3.3.8 filesystem harness,
  one test, 14 assertions, zero failures/errors/skips. This exercises the
  private-file guard, not the complete receipt runtime. The historical
  regex-redaction proposal is not merged: preserve evidence identity while
  addressing credential exclusion at the observation boundary. Full current
  suite, live adherence and credential-leak review remain outstanding.
- Historical loop reliability: the current detector counts code lines rather
  than comments and file length; keep explicit admitted file boundaries,
  not a directory-wide permission to create files. Corpus banner and lossless
  process output already exist. Harden private receipt journal reads and
  appends against symlinks, hard links, nonregular files and unsafe modes.
  Adherence probes now reject unknown/duplicate law citations and print
  response digests rather than arbitrary model text. Runtime tests pending.
- Five additional branch tips reconciled: agent error status, council
  fenced JSON, verdict-test alignment, nearest verification owner and the
  empty BIZ run branch. Existing production and receipt guards prevail.
  Full MASTER suite and remaining BIZ publication gates are not certified.
- BIZ exact published verifier/test blobs ad7dc58 / 34972ff: Ruby 3.3.8,
  9 tests, 45 assertions, zero failures/errors/skips. PDF process injected;
  actual document and print acceptance unverified.
- Historical agent error, fenced JSON and verdict-order branches have
  stronger existing owners. Provider errors retain failed receipts, local
  journal failures propagate, and fenced JSON is accepted only as a whole
  response. Standalone verification now finds each nearest fixed test
  owner and refuses missing owners; arbitrary executable hooks not admitted.
- BIZ: restored grant-row integrity and exact decimal arithmetic for the
  current financing, investment, result and liquidity tables in the
  existing verifier. No duplicate financial model or obsolete build tree.
  Missing budgets, unsupported table shapes and inconsistent sums refuse
  verification. Editorial, source, legal, funding and PDF visual approval
  remain separate; no application or new financial claims were created.
- Reconciled seven more branch tips against current owners: STUDIO catalogue
  freshness, promotion window, receipt accounting, video rate source and
  gallery captions; OPENBSD verification contract and zone comments. Native
  parser dispatch: exact published verification.rb blob
  a69a674a45ac235139ab64a70da92e0342c54ff4, Ruby 3.3.8, one focused test,
  14 assertions, zero failures/errors/skips with stubbed command execution
  and production identity. No claim of real OpenBSD parser acceptance.
- OPENBSD verification now fails closed for paths with no native parser
  rather than certifying arbitrary scripts or prose with a DNS check.
  Native config checks still run independently. Zone comment cleanup leaves
  every record and serial unchanged. Off-host native parsing remains
  required; no host changes were performed.
- STUDIO catalogue freshness, promotion-window and video rate-source
  branches already have current owners in repligen/models.rb and doctor.rb.
  Spend reporter now scans the canonical subject root and flat checkout
  receipts; malformed/negative costs stay unknown. Gallery rejects empty
  captions and omits missing soundtracks. Source changes: 5f12df1 and this
  reconciliation; runtime and rendered acceptance remain open.
- #64: six recurring clash rulings admitted to constitution 1.5.0, validated
  at load with regenerated entry projections (e0d88f9).
- #65: systems leverage, pattern transfer and subtractive design admitted
  through the existing MINIMUM_EXPRESSION law; adversarial review uses the
  existing independent council ballots (e0d88f9, b4a96db). No duplicate
  policy tier, arbitrary numerical taste gate or fourth mandatory model.
- #66: velocity-preserving bottom sheet (77d0e5d). Exact published spring
  source and test blobs d1066d90feda1613e4577d804bcaf50a67217156 and
  d64530d4d146faa0bf44d6fb1b893d0190f36195: Node 22.16.0, 8 tests,
  zero failures/skips. Browser, focus and device acceptance remain open.
- #58: shared subject batch and corrected private subject discovery
  (fc29840); mastering and portrait craft (d279213). No private media,
  consent records, paid training, or generated demo imported from the branch.
  Preserve outstanding training rights, credentials, listening and render gates.
- #61: optional manual off-host workflow now invokes existing verification
  and JavaScript contracts (fa0ab02). Hosted execution remains unverified;
  it does not replace native or complete application checks.
- Branch audit: 68 non-main refs compared for divergence; historical sweeps
  and restorations remain for selective review, not wholesale import. Resolved
  merges retain original ancestry for the clash, design, spring and workflow
  branches. Other branches remain intact. The repository-wide completion
  checklist cannot be retired until the remaining requirements have evidence.

- Uploaded Qwen patch: literal ID and class-name detectors and regression
  fixtures (5d520f4); rendered uniqueness and third-party class contracts
  still require review. Uploaded DeepSeek patch: MINIMUM_EXPRESSION,
  contextual anti-pattern guidance, generated entry parity and evidence guide
  (9054d7d); live local adversarial probe and ordinary review prompt (3fb987c).
  Reject blanket keyword refusals, arbitrary shell harnesses, separate policy
  files and a second hosted CI or subtraction-report schema. Existing
  constitutional sources, integration receipts and verification lane own these
  requirements. Full current-revision tests and live probe remain unverified.
- #62–63: manually integrated reference audit and bounded generated law digest
  in a68ca06. Run the complete core suite and generated-contract parity check
  on the current revision; publication is not verification.
- #61: local core verification and committed Rails diff lint in 350dd91.
  No hosted Actions workflow: the operator prefers local checks and hosted
  billing is locked. Run `cd MASTER && rake verify`, then
  `BASE=<comparison-revision> rake rails_lint` with RuboCop installed.
- #51, #57: current main already contains the dynamic visual-candidate receipt
  selection and fail-closed ACME handling. Review any remaining useful
  extraction against the current owners and tests, not stale branch copies.
- #58: keep private source photos and weight archives outside publication.
  Verify per-subject consent, one registry, canonical training paths, provider
  identity and pinned version before extending the batch; review Dilla
  air/width changes with actual listening, loudness and headroom evidence.
  Do not import generated renders, sidecars or unrelated source photos as proof.
- #13–15: do not restore historical trees wholesale. Recover unique missing
  capabilities only after comparison with current owners; retain branch history.
- #31–34: retain the individual outstanding items above; do not add the
  proposed parallel directories or treat source reconciliation as acceptance.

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
Current-revision full-suite acceptance verified 2026-12-12 at `80edfb1c`:
the dogfood gate requires `master check MASTER` clean, and the core's own
long-method leads were closed through cohesive-phase extractions (`cfc78ca8`
and siblings), so `rake verify` passes end-to-end on the current revision —
dogfood PASS with 0 findings across 185 measured files, agent-contract
parity PASS, 995 runs, 8,986 assertions, zero failures, errors or skips, and
the boot smoke PASS (independently re-run on hosted Linux, Ruby 3.4.7 with
the user-space sysroot). The over-eager-split guard stays in force against
fragmenting extractions.

## Scientific invention and physical embodiment

Tree-owned open entries are tracked in [BIZ](../BIZ/TODO.md); historical evidence remains here.

Future operator brief, 2026-12-06: explore whether MASTER can support physical
embodiment, civil spacecraft and ocean research, additive fabrication and
non-chemical propulsion. This is research, not an approved vehicle, budget,
engineering baseline or autonomous actuator authority. BIZ owns the mission
research; use its existing aerospace additive-manufacturing brief. MASTER owns
reusable scientific method; STUDIO owns generic fabrication tools.

- [ ] Design a domain-neutral research workflow using existing provenance, council, receipts and verification: exact source, claim identity, scope, assumptions, uncertainty, contrary evidence, next discriminating test and revision history.
- [ ] Separate mathematical consistency, testable hypothesis, controlled observation, independent replication and qualified subsystem/mission acceptance. Preserve null and negative results; never elevate simulation, model votes or publication into experimental evidence.
- [ ] Develop literature/source verification and adversarial artifact review before proposing controlled research; record null hypotheses, uncertainty and plausible conventional explanations. Human experts retain experimental authorization and safety-critical control.

The original concept is a research direction. The first deliverable is a
traceable evidence review, not a propulsion blueprint or an operational craft.

## MASTER web continuity

The native face, preview and Rails ingress are independently opt-in. Preserve
the legacy production origin and service until their successors have evidence.
The inspected source revision is `beb242470c82327376a61d822cea1692443953d8`;
its routes are in `MASTER/web/config/routes.rb` and customer schema in
`MASTER/web/db/schema.rb` at that revision. A source inventory is not a data
backup, proof of the running revision, or permission to perform paid actions.

Verified on a disposable Linux sandbox, revision `6893681d1c4fcef8278bedd74f253bc3c7902a27`, Ruby 3.3.8 and zsh 5.9: MASTER regression suite 184 tests, 4,106 assertions, zero failures/errors/skips; live WEBrick rehearsal passed asset identity, HTTP authorization, preview isolation and listener release. Earlier revision `64a2598b08c454f443bc02ebd25cfbdfe8e12ed5` additionally passed the Rails face contract (5 tests, 90 assertions) and browser speech unit tests (2 tests). The current constitutional scan measured 79 files and reported four remaining structural findings in the constitution test and Rails lint tools. These receipts do not establish real browser rendering, native OpenBSD, paid API migration or production cutover.

2026-12-07: revision `d39ef6d3cccc5a11b0e25ecbc3fcfe79ba83505a` passed 190 MASTER tests, 4,130 assertions, zero failures/errors/skips and the constitutional scan (79 measured, zero findings, 28 intentional fixtures). At `be3f29d6b2248a9fc3c6a04330c59659a4e45511` both Falcon 0.57.0/Rack and WEBrick 1.9.2 passed live loopback rehearsals after correcting bodyless Rack requests. At `6a6ecd1f7c3cdeecef20e380de6036e3dd8c8507` the Rails face contract, speech unit tests, all six chrome i18n baselines and CSS fallback drift passed. The subsequent changes did not alter those assets or lint tools. These are Linux observations, not native OpenBSD startup or actual browser rendering proof.

Browser evidence, 2026-12-07, revision `a4c7206969dfc976670eeb550e23f821564cc209`: Chromium Headless Shell 159.0.8154.6 with software WebGL rendered the canonical local HTML at 1280x800, 390x844 and 320x568. Each had one canvas, no horizontal overflow or JavaScript errors, and honored the reduced-motion preference. Forced WebGL context loss at desktop size switched to Canvas2D with one canvas. The mobile capture showed weak eye/mouth definition. Revision `5933ca100c5d95e66af75f0996bae376c0492ee4` refines projected negative space and stops the animation after settling when idle. The sandbox expired before the revised rendering could be verified. HTTPS embedding, terminal interaction in a real browser, visual acceptance and repeat verification remain open.

Browser acceptance, 2026-12-07: at `5b47460ccf617ce24b203b9f855ea4679f0c5d1f`, actual Chromium/WEBrick verified idle frame cessation, wrong token rejection, authenticated /help, morph during a delayed real HTTP request, return to rest, token-input clearing, WebGL context-loss recovery and preview controls. Three rendered mobile treatments were compared; `64cf748674a1e016b547b03dc135671360971e91` selects the more legible face with stronger sockets and larger points. The tested sandbox particle blob matches the published blob `0eee4f693d147adbb6cc0c3a906a111c5e65c7a0`. Local synthetic HTTPS origins verified approved sandboxed preview framing and CSP refusal of both unapproved framing and operator framing. The opt-in Chromium integration test at `2fc20eba8e29d8d4d74dbf573b7c8f09f1eea2cb` passed against the sandbox checkout with that particle blob and test file. Web regression 19 tests/152 assertions and Rails face contract 5 tests/92 assertions passed. Real public HTTPS, native startup and independent aesthetic acceptance remain unproved.

2026-12-09: revision `cc0afc567df20eded2d187db296719586b29d4bc` passed 34 web tests (259 assertions), 11 Rails face contracts (216 assertions), and the live WEBrick loopback rehearsal, including login, cookie restore, logout, revoked-cookie rejection, exact asset identity and listener release. Local speech tests passed at `3f7682bb65f951ee7f0f1538668fe67a150bb52d` (2 tests). Ruby 3.3.8 on disposable Linux is compatibility evidence, not OpenBSD/LibreSSL acceptance. The revised Chromium test has syntax proof only; actual rendering, sensor permission, remote inference and cutover remain open.

2026-12-09: at `e58d1cc82c59ba5a19f58861a9b6557566d0286e`, the native browser adapters passed 8 browser tests (77 assertions) and 23 perception tests (194 assertions), including real Lightpanda 1.0.7 same-origin JavaScript replay and Obscura 0.2.8 face PNG capture at 1280x800 and 390x844. Disposable Linux Ruby 3.3.8, sandbox egress denied during final smoke tests. Replay uses synthetic HTTP fixtures, not an actual remote origin; Obscura screenshots do not certify browser compatibility, font loading, animation or aesthetic acceptance. No installed binary or production change was published.

2026-12-09: at `5bbb2b557ca90fd87755f4a0d30b55c7d713b969`, pinned Linux x86-64 browser releases passed real downloads, SHA-256/size checks, private extraction, verification and no-download repeat preparation. Installer suite 6 tests/34 assertions; installed-engine smoke suites 8/77 and 23/194 under sandbox deny-all egress; zero failures, errors or skips. Full MASTER rake test could not load the Brgen domain registry in the sparse checkout. macOS/ARM64 assets pinned from release metadata, not executed; live-site compatibility and independent visual acceptance remain open.

2026-12-09: revision `e1df736d8f4806dcd06e61d3fd38e0a93f4ad3ce` passed the full MASTER suite from a complete checkout: 622 tests, 5,963 assertions, zero failures/errors/skips. Linux Ruby 3.3.8, libvips 8.18.0, ruby-vips v2.3.0 source loaded via RUBYLIB; no target-platform TLS proof. With sandbox egress denied, real installed-engine smoke tests passed (browser 9/96, perception 24/200). Guarded public snapshots of example.org, www.openbsd.org and www.ruby-lang.org/en/ were replayed from captured resource bytes: static extraction 0.50, 24.28, 14.98 ms; Lightpanda 903.51, 1035.38, 5813.49 ms respectively, including admission/startup/resource replay. Text matched only OpenBSD; Ruby replay refused two resources. Single observations, not a controlled performance distribution or live-site compatibility proof. The compare mode retains static evidence, records resource digests and separates fetch/extraction timings. Configured Chromium acceptance retains precedence; unchanged owned-input Obscura observations are cached. No renderer substitution, VM23 work or independent aesthetic acceptance.

- [ ] Verify the native face on an independent HTTPS origin and real browser; leave legacy routing intact.
- [ ] Verify Rails preview and ingress independently, including credential separation, transcript isolation, full reply delivery and rollback of each configuration override.
- [ ] Preserve the paid API's existing `api_keys` and `api_copy_reviews` records, token digests, subscription identifiers, usage periods/counts, and receipt provenance. Compare against an authorized read-only snapshot before considering migration.
- [ ] Prove the existing API contracts for lint, copy review, key status/rotation, portal, checkout and authenticated Stripe webhooks on isolated fixtures. Test atomic quota accounting, replay, invalid signatures, revoked keys and failed operations without real charges.
- [ ] Preserve pairing issue/list/revoke and administrative authorization, persistent chat/session isolation and history, cancellation, dashboard, TTS and event streams; verify actual legacy owners and data before migrating them.
- [ ] Prove native OpenBSD startup, TLS routing, resource limits and restoration of the retained release before any production cutover. Do not run the rehearsal or heavy tests on vm23.

## Recent /fix and product requirements

Tree-owned open entries are tracked in [RAILS](../RAILS/TODO.md), [OPENBSD](../OPENBSD/TODO.md), [STUDIO](../STUDIO/TODO.md) and [BIZ](../BIZ/TODO.md); historical evidence remains here.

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

### GLM five-root /fix receipt, 2026-12-10

First `master check` measurement of all five roots on one revision, `9d6f75c5`, Linux Ruby 3.3.8, no local model, no vm23 operations.

- master0: MASTER 21 findings, 168 measured, 32 intentional fixtures. RAILS 44. STUDIO 167. Every finding on those three roots is ruby_long_method (BOUNDED_LOAD), the PR #2 review signal, not a violation; the counts are leads for their natural owners and no behavior was refactored to improve them.
- master0: OPENBSD 26 findings: 5 shell_strict_mode, 21 shell_batch_delete. BIZ INCONCLUSIVE 0 findings; 10 measured, 8 unmeasured binaries.
- repairs0: OPENBSD/mirror/etc/daily.local and weekly.local gained `set -eu`. Every fallible step in both scripts already routed its own predictable failure through `|| logger`, so strict mode only catches unknown failures; `sh -n` passes and no in-repo caller or test owns these files.
- dispositions0: stale_ci_cleanup.ksh keeps no shell options by recorded design — it is dot-sourced by resource_guard.sh and the 2026-10-23 guard death is documented in the file. pub5-alert is a bounded best-effort watcher whose missing-stamp and absent-tool paths legitimately fail inside the watch. ci-run.ksh is a two-statement refusal that exits 69 unconditionally. The ci-sync.ksh and rails-sync.ksh batch deletes sit behind an app allowlist, pinned /home/dev/pub5 roots and non-symlink validation; they are the tree replacement itself.
- repairs0: three generated-mirror-worker tests never executed the worker: the fixture extracted word 3 of the generating command, the literal "printf", instead of the escaped worker bytes at word 5, so `/bin/sh` died at line 13 on a printf with no arguments. test_rails_release now takes word 5, and the transaction — install, acknowledgement, rollback, foreign-change arbitration, lock release — runs for real: 30 runs, 190 assertions, zero failures.
- repairs0: test_fix expected the retired stale-HEAD refusal wording; /fix restarts fresh on a clean descendant and /resume refuses (repair_journal sequence_plan, require_clean_advance), so the boot line the test now asserts says exactly that.
- suites0: MASTER 804 runs, 7679 assertions, zero failures; STUDIO 54 files, zero failures; RAILS 123 files, zero failures. App-level Rails integration tests and every operator-gated acceptance stay open.

### GLM RAILS /fix receipt, 2026-12-10

`master check RAILS` on main (base `d841d54`, plus the rc-block-parity and
probe-encoding commits), hosted Linux sandbox, Ruby 3.2.6 built user-space,
no local model, no vm23 operations. Findings: 44 — 18 ruby_long_method,
22 markup_class_names, 2 html_duplicate_id, 1 ruby_sql_string,
1 ruby_silent_rescue — across 3297 measured files.

- repairs0: `RAILS/test/locale_copy_contract_test.rb` must rescue exactly
  the YAML load failures it handles and skip unreadable files, which remain
  locale_contract_test's finding; the detector finding is cleared 44 -> 43.
  The same repair landed in flight from the concurrent "Finish RAILS
  detector repairs" push (`rescue Psych::SyntaxError, SystemCallError / next`),
  and the integrated tree carries that version.
- repairs0: `RAILS/test/method_length_ratchet_test.rb` was an unregistered
  standing red on main: the pub6 import restored `outbound_http#request`
  (41) and the RI-011 session-boundary test (31) under measured roots, while
  the ceilings said 38 and 6. A worktree measurement at the revision the
  ceilings were last re-pointed (`9d6f75c5`) shows the true numbers were
  already 2/41 and 7/71 there, so this is a miscount, not new growth.
  Re-pointed shared to [2, 41] and brgen to [7, 71] with the dated reasons;
  `outbound_http#request` keeps its recorded one-protocol-step disposition.
  The same window's concurrent repair push then split or moved every brgen
  method under the limit, so brgen follows the work down to [0, 0]; shared
  remains [2, 41] on the integrated tree.
- dispositions0: place.rb `within_public_bounds` interpolates only a frozen
  constant's keys and a code-controlled column name, range endpoints are
  bound; a full bind rewrite is a Rails-runtime change, recorded as an
  evidence gap. Both html_duplicate_id findings are mutually exclusive ERB
  variants (`bol`/default nav bar, tracks/empty state), verified by branch
  reading. markup_class_names is the product dialect; long-methods are the
  recorded leads. No behavior was refactored.
- audit0: PR #31 item 2 — outbound HTTP callers against the boundary:
  `Fediverse::Client` routes through `Shared::OutboundHttp`; the payment,
  OAuth and oembed clients reach fixed operator-configured endpoints, out of
  the boundary's "URL someone else chose" contract; `DemoMedia` is seed-time
  operator-curated with a documented rubocop exception. No in-contract bypass.
- audit0: PR #31 item 8 — horizon exclusion holds by discovery, not marker:
  all seven fleet consumers read `RAILS/apps.yml` only, nothing reads
  `apps.horizon.yml`, and no yml glob reaches the RAILS root. Item 6 —
  worker artifact equivalence: `amber_jobs` and `bsdports_jobs` are
  byte-identical with names normalized; `brgen_jobs` differs only in its
  enabled-status comment (recorded with commit `e511ccba1`).
- suites0: RAILS contract suite 127 files, 640 runs, zero red. MASTER 60
  test files: 56 green; `test_browser` green after installing webrick and
  the ruby-vips gem; the remaining reds are this sandbox's missing native
  `libvips.so.42` (test_rails_capture, deliberate hard failure per
  VIPS_FIRST) and missing `zsh` binary (test_tools, test_tool_gates).

Waves 4-6 on the integrated tree (re-measured at this receipt's revision):

- openbsd0: findings unchanged from the five-root receipt — 3 shell_strict_mode
  and 21 shell_batch_delete — and every recorded disposition verified against
  file contents: ci-run.ksh is the two-statement exit-69 refusal,
  stale_ci_cleanup.ksh is the dot-sourced fragment with the 2026-10-23 guard
  death documented in place, pub5-alert is the bounded best-effort watcher,
  and the ci-sync/rails-sync deletes sit behind the app allowlist, uid match,
  non-symlink root checks and the `$app|__shared` source restriction. One
  observation stays operator-owned: rails-sync.ksh pins `/home/dev/pub5`
  while the apply lock was renamed to `pub6-apply.lock`; the paths follow the
  host checkout's actual name at migration time.
- studio0: findings grew past the five-root receipt's all-long-method record:
  7 js_debug lines in `dilla/render_evidence/tools/compare_render_canon.js`
  are that tool's intended stdout summary, not leftover debug output, and 3
  empty rescue blocks are the documented optional-dependency idiom
  (`rescue LoadError` + comment, with `defined?` as the real verdict).
  157 ruby_long_method stay the recorded leads. Suite: 54 files; everything
  green except 10 files red on this sandbox's missing native
  `libvips.so.42`; `als_test` green on rerun.
- biz0: `BIZ/verify.rb` at this revision checks all 8 document pairs and
  reports its own honest state: structural and arithmetic checks pass,
  `self_constructing_space_ship` INCONCLUSIVE for a missing result or
  liquidity budget, and FAIL overall on unverified visual, content and
  financial acceptance — the operator-gated part, unchanged.

### GLM TODO reconciliation receipt, 2026-12-10

Whole-file inventory of this checklist: 374 open items. Closure requires the
item's own recorded evidence class; the following were closed this run and
the rest carry their recorded gates.

- reconcile0: TODO/FIXME and unimplemented-method inspection closed — zero
  real debt; all hits are law prose, the BIZ marker detector and its fixtures,
  or abstract interfaces with concrete implementations and contracts.
- reconcile0: #31 closed with all eight items verified against current owners
  (see the disposition above); #30 items 3/4/7/8 verified by running the
  commands on this revision — the checkbox stays open for its council and
  scientific-review gates.
- reconcile0: `outbound_http_transport` closed (44 runs, 136 assertions, bare
  Ruby); `redundant_core_require_cleanup` reconciled — the detector is absent
  from pub6 and its concern is owned by `Scan.cross_tree_dependencies` and
  `check_requires_resolve_test`.
- reconcile0: `master check MASTER` on this revision: 40 findings, all
  ruby_long_method (BOUNDED_LOAD) leads, no new rule classes; `generated_asset_freshness`
  stays open — its check runs but is INCONCLUSIVE here without
  precompiled app assets.
- evidence-gap: `historical_finding_reconciliation` — the P01-P11 enumeration
  is not in the reachable checkout history (depth-limited clone) nor in the
  bodies of PRs #41–45; reconciling it needs the full history or the PR that
  introduced the list. The current-revision reproduction of the five-root
  scans it asked for is complete (this and the five-root receipt).

### GLM dependency and browser receipt, 2026-12-10

- deps0: the sandbox gained its missing native dependencies in user space —
  official Debian packages extracted unprivileged into a private sysroot
  (zsh 5.9, libvips 8.18.1) plus the Nokogiri gem. No host mutation; the
  recorded gaps "missing zsh", "missing libvips.so.42" and "edition
  comparison requires Nokogiri" are closed for this environment.
- suites0: the complete MASTER suite on this revision: 872 runs, 8,064
  assertions, zero failures, errors or skips — first run with every declared
  check executing, including the media and browser/compare tests earlier
  receipts had to skip.
- repairs0: that run exposed one standing red on main — `d32dcbd0` rewrote the
  readiness refusal and dropped the per-gate "/redeploy dns-prepare" /
  "/redeploy dns-topology" hints its test (UX034, actionable failure) asserts;
  the commands are still admitted scopes. Restored the gate hints on the
  three issue lines; the DNSSEC contract file runs 20 tests, 158 assertions,
  zero failures.
- browser0: real headless Chromium against the live `Master::Web` loopback on
  this revision: the face renders one canvas at 1280x800, 390x844 and 320x568
  with no horizontal overflow and no JavaScript errors; wrong token rejected,
  auth clears the token field, /help returns truthful status, Tab shows a
  focus ring, controls are 44px, new output does not steal scroll from a
  reader above the fold, and the idle field settles to the 83ms (12fps)
  breath after the 5.2-second gather. Closed `face_in_a_real_browser`,
  `master_face_breath`, `UX061`, `UX067`, `UX069`, `UX072` and `UX074` with
  these receipts; `browser_vision_end_to_end` stays open for real camera and
  local inference.

### GLM finish audit, 2026-12-10

Whole-checklist disposition after the finish pass, so every remaining open
row carries its named gate and no row is left unclassified:

- openbsd0, repair and console gates (OPENBSD section, `openbsd_appliance`,
  `openbsd_runner_acceptance`, `recovery`, `second_offhost_backup`,
  `monitoring_and_crontab_on_vm23`, `two_consecutive_deploys`,
  `syspatch_in_a_console_window`, `full_check_after_deploy`,
  `privilege_migration_on_vm23`, `manual_pages_on_openbsd`,
  `prompt_parity_on_a_live_openbsd_shell`, `openbsd_native_suite`,
  `outbound_http_host_egress`, `csp_enforced_on_vm23`,
  `bsdports_lifecycle_on_openbsd`, `watched_all_target_deploy`,
  `deploy_failure_trap_window`): every one needs a native OpenBSD console or
  the vm23 host; vm23 deployment stays deferred until explicitly authorized.
  No OpenBSD host changes were performed.
- credential and provider gates (`github_token_rotation`,
  `remote_branch_aliases`, `assistant_calendar_or_mail_live`,
  `selfie_route_live`, `payments_in_provider_staging`, `paid_plans_live`,
  `oauth_callbacks_live`, `shell_init_credential_rotation`, STUDIO `lora_*`
  and `paid_media_cost_proof`, `unregistered_domains`, `dnssec_ds_at_registrars`,
  `city_registry_matches_dns_and_tls`): need registrar, provider or credential
  access outside this sandbox; no paid operation was run.
- rights and material gates (`human_accessibility_participant_review`,
  `search_focus_shadow`,
  `messaging_channel_choice`, `session_browser_post_policy`,
  `nmap_licence_boundary`, `assessment_business_hypothesis`,
  `runtime_wishlist_reconciliation`, `account_wide_transcript_coverage`,
  `deepseek_findings_export`, `checkout_steps_design`,
  `amber_outfits_on_the_real_catalogue`, `biz_template_preserve_first`,
  STUDIO consent, private media and likeness gates, `wenche_subject_consent`,
  `repository_visibility_and_history_containment`): need a specific operator
  decision or consent record, not a blanket instruction.
- ears gates (`voice_by_ear`, `advice_quality_human_review`, `dilla_by_ear`,
  `reference_workflow_with_a_real_link`): need human listening.
- device gates (`android_consent_ux`, `android_termux_install`,
  `pwa_on_real_devices`): need a physical device.
- horizon and capability gaps (Capability gaps + Product horizon): recorded
  as aspirational with `agent_policy: ignore`; admission requires the recorded
  pick/workstream. Where an item is already implemented as a current feature
  (for example the deterministic feed ranking) the completed convergence row
  carries the receipt; the horizon rows stay aspirational by policy.
- kernel features verified absent, kept open with their precise scope:
  `law_reload_diagnosis` (no resident law reload exists — every command does a
  fresh `Constitution.load` and the law CLI already records root and digest),
  `cli_session_receipt_observability` (no redaction layer exists in
  `receipts.rb`), `council_readiness_admission`,
  `external_git_root_boundary`, `conversation_quality_replay`,
  `task_outcome_learning`, `security_capability_graph`, `event_replay`,
  `studio_provenance`, `search_quality`, `moderation_governance`,
  `installation`, `structural_craft`, `unified_command_language`,
  `media_effects`, `amber_similarity_right_sized`,
  `master_voice_browser_dsp`, `master_voice_cooler_default`,
  `ops_alert_channel` (needs an operator-owned relay and a secret held
  outside the tree), `historical_finding_reconciliation` (P01–P11 list is
  unreachable: absent from the full 1,619-commit history, all branch and PR
  refs, and the GitHub API).
- Rails acceptance (`rails_current_revision_acceptance`,
  `rails_focused_feature_acceptance`, `rails_budgets_and_ratchets`,
  `rails_host_seo_indexability`, `rendered_accessibility_acceptance`,
  `rendered_design_threshold_calibration`, the app-browser rows and the
  remaining UX ledger): the apps' lockfiles pin Ruby 3.4.7; the lane attempt
  is recorded in this session's receipts with the exact state it reached.

### GLM Rails lane receipt, 2026-12-10

The app CI lanes ran for the first time on a fresh checkout of current main
(Ruby 3.4.7 built user-space with psych against the user sysroot; bundles
resolved frozen; the Ruby-native `build_all_css.rb` generated every app's
CSS, which the bare rails_test step needs):

- amber0: 571 runs, 2,970 assertions, zero failures, zero errors, 3 skips
  (lane exit 0).
- bsdports0: 274 runs, 900 assertions, zero failures, errors or skips
  (lane exit 0).
- brgen0: the first full lane run exposed a real standing red on main — the
  city-context admission middleware refuses a recognized host without its
  city row, and no test bootstrap seeded the catalogue, so 140
  request-scoped tests answered 503. Repaired in-tree: brgen's test_helper
  now syncs the city catalogue once at boot with the same guard and
  idempotent upsert `db/seeds.rb` uses, replacing four ad-hoc per-file
  syncs as the owner. The repaired serial run (PARALLEL_WORKERS=1; parallel
  workers thrash SQLite inside this container) cleared the whole 503 and
  asset classes: 2,689 runs, 13,791 assertions, 46 failures and 6 errors
  remain, verified NOT routing — a traced probe shows the marketplace
  engine serving subpaths with a rendered page — splitting across
  marketplace listing/checkout/store/cart content expectations,
  ApplicationHelper rendering and search-palette behaviour, each needing
  its own evidence-backed repair. brgen's other lane steps pass: six
  lints, importmap audit, rubocop, brakeman (after a real repair, below)
  and seed replant/truncate.
- security0: bundler-audit on a fresh advisory DB flagged real
  vulnerabilities across the fleet: a critical code-execution advisory in
  image_processing < 2.0.3 (operation dispatch) — amber and bsdports pinned
  "~> 1.2" and sat at 1.14.0; brgen's unpinned dependency already resolved
  to 2.3.1, proving 2.x works on this stack — so both pins moved to
  "~> 2.0" and both suites re-ran green on it (571 and 274 runs, zero
  failures, zero errors); websocket-driver, websocket-extensions and
  addressable advisories resolved by bundle updates; and a
  Medium-confidence SQL-injection warning on takeaway's `by_numeric`
  repaired for real by replacing interpolated Arel.sql with type-safe
  Arel attributes and nulls_last ordering (41 takeaway tests green,
  brakeman clean).
- rubocop0: the lane's autocorrect pass produced only formatting-level
  fixes (amber: item model and three outfit services; brgen: sitemaps
  controller and share draft); the plain passes report no offenses.
- acceptance0: `rails_current_revision_acceptance` stays open pending the
  remaining brgen product-scope classes and a system_test lane with a real
  browser on the supported host; `generated_asset_freshness` executes
  clean fleet-wide ("generated_asset: checked fleet assets") now that
  every app has its built CSS.

- UX input/terminal/diagnostics/command_help classes (UX001–UX060): interactive
  TTY acceptance of the master CLI; UX browser classes beyond the face
  (UX062–UX066, UX068, UX070, UX071, UX073, UX075–UX090) need the emulated
  media and forced-colors contexts and the remaining rendered surfaces.

### Session handoff reconciliation, 2026-12-13

The root `HANDOFF.md` (added with the dilla v2 renderer, `258c9d3f`) was
reconciled into its owners and removed; the root keeps the five project
directories and native files only. Facts that still govern current work:

- dilla0: `STUDIO/dilla/dilla_v2.rb` is merged and additive; the old
  `dilla.rb` is unchanged. It reads `STUDIO/dilla/data/dilla.json`, parses
  chord symbols, voice-leads a four-note Rhodes voicing and renders filtered
  bass, pad, lead, synthetic drums, kick sidechain and a short stereo delay;
  `--list --bars --bpm --seed --drums --groove --kit --out` are supported.
  The 8-bar test render runs in about 18 s at 44.1 kHz stereo. Listening
  acceptance is still NOT PERFORMED; the technical render is not a quality
  verdict. Audition, render all 14 `dilla.json` engine progressions, A/B
  against the old engine and only then replace or merge; add render tests
  and a catalogue command. (Owners: `dilla_music`, `dilla_by_ear`,
  `studio_current_revision_acceptance`.)
- lora0: the supplied Replicate token returned 401 on `/v1/account`; no
  training started and no spend occurred. `merethe` is the Wenche subject
  (destination `anon987654321/wenche-flux`, trigger `MERETHE`): 12 captioned
  images, 700/600 permissions, `lora.rb validate --json` reports
  `training_ready=true`; the only warning is the pinned model awaiting human
  likeness review. Train only with a valid token:
  `REPLICATE_API_TOKEN=... ZIP=<working zip> ruby STUDIO/selfie/train.rb
  --subject merethe --approve-spend-usd 15`; standard 1000 steps on the
  pinned `replicate/fast-flux-trainer` version. `johann` and `ragnhild` sit
  at 6 dataset images and are blocked by `dataset_image_count` (minimum 12);
  they need more rights-cleared source photographs. `jorgen` is blocked: no
  consent, no dataset, only four unverified images. Do not lower the
  12-image quality floor to force the other subjects. (Owners:
  `lora_source_refresh_and_paid_training`, `wenche_subject_consent`,
  `lora_route_end_to_end`.)
- privacy0: the private LoRA data under `STUDIO/selfie/lora/merethe/` is
  ignored by git; do not commit it or any API key.
- repair0: a full `master fix all` was attempted and blocked by repeated
  agent-server 504 timeouts on large contexts. Standing instruction: do not
  mass-refactor the STUDIO `ruby_long_method` review-threshold findings;
  use scoped, per-file repairs and review each extraction.
- environment0: the operator's repair sandbox runs Ruby 3.3.14 from a
  private prefix with a zip wrapper standing in for the broken system zip;
  `ksh` is absent, `sh` and `ffmpeg` are available. vm23 remains untouched
  by repair and validation.

- [ ] Persist a run-scoped phase receipt before every blocking operation and terminalize incomplete phases on recovery. (Checkpoints now precede each blocking phase: model preflight, scope, baseline, repair per pass, rescan, verification, council review, perceptual review and integration review; recovery terminalizes the abandoned phase as `transition_missing`. Exhaustiveness over every blocking call is unproven.)
- [ ] Require and verify durable handoffs from mission link to budget, plan, pass, proof and delivery; name a missing edge as `transition_missing`.
- [ ] Stream phase-owned child output and process exits into the existing event bus and run receipt.
- [x] Show only run-scoped current progress in status; reject historical logs, stale heartbeats and PID-only claims. (2026-12-20: status reads the current mission's checkpoint for phase and age and the live lease for exclusion, nothing else. A held lease with a checkpoint older than 900s prints `no checkpoint for Ns`; a fresh one prints `progress unverified`. `test_status_reads_the_current_checkpoint_and_never_a_pid` holds the real lock, plants a `pid` file and a `repair.log`, and asserts the line carries neither.)
- [x] Parse flagged `/fix` targets consistently in process status, mission routing and lifecycle receipts.
- [ ] Supervise blocking phases outside the repair process; on missed liveness, capture bounded diagnostics, terminate the process group, roll back and release the lease.
- [ ] Resume from the last completed phase, with its recorded recovery action, rather than from an opaque active run (the journal logs `resuming from <phase> after <action>`, status shows it, and pass numbering already continues; completed phases are still re-scanned rather than replayed from stored findings)
- [ ] Replace competing fixed pass/time displays with evidence-driven convergence, dynamic phase deadlines and one policy-owned outer safety boundary.
- [ ] Verify an end-to-end stalled preflight: the supervisor emits `transition_missing`, terminalizes the receipt, releases the mission lease and permits a clean resume.

- [ ] Verify materially distinct alternatives (at least subtraction, correction and reuse), rejection of superficial variants, reciprocal council challenge and evidence-driven synthesis in ordinary and /fix routes.
- [ ] Expand whole-composition redesign only where scope and proof permit.
- [ ] Measure convergence, budgets, candidate outcomes and learning.
- [ ] Run all candidate, transaction, rendering and regression tests.
- [ ] Finish minimal MASTER/web face, logo, mic/camera/battery, terminal and prompt.
- [ ] Remove obsolete chrome without losing essential controls or accessibility.
- [ ] Verify single volumetric particle renderer, sculptures, morphs, stillness, asset parity and context recovery.
- [ ] Improve cinematography-specific critique within the existing council.
- [x] Reconcile obsolete ASCII/WebGL-off fallback acceptance wording (source contract only; browser proof remains open).

### GLM offline verification receipt, 2026-12-17

Branch `fix/glm-todo-reconciliation` re-based onto upstream `8a14f414` and carried at `1da43614` (PR-only work, nothing published), hosted Linux sandbox, user-space Ruby 3.4.13 against LibreSSL 4.4.1 rebuilt per the recipe recorded in MASTER/GLM.md, no local model, no vm23 operations, no server-side change. The sandbox recycled twice mid-task, wiping the earlier branch each time; this branch was re-derived from upstream and reconciled against current main — the BSDPorts dependency budget, the pre-commit boot gate, and the certificate-pipeline length had already been fixed upstream and were not re-applied, and the three radio tunnel JS reds recorded on 2026-12-17 morning were also resolved upstream by the radio/TRYM merges.

- repairs0: `.githooks/pre-push` ran its boot smoke with nonexistent `MASTER/bin/ruby` (pre-commit was fixed upstream, pre-push was not), so pushes touching MASTER/lib, law or data died with Errno::ENOENT before booting; it now uses `RbConfig.ruby` like the snapshot tool beside it (`5a1e0243`), and `test/test_boot_smoke.rb` refuses the phantom interpreter in both hooks.
- repairs0: the exact-bytes release gate (`test_reviewed_script_migration_requires_exact_bytes_and_keeps_master_separate`) was red on pristine upstream: `135c29b` retired the vm23 libvips block from `OPENBSD/mirror/etc/daily.local` without re-pointing `SCRIPT_PREIMAGES`. The pin now matches the shipped bytes `d462dd8d` (`8234e950`); the other seven entries already matched, re-probed on this base.
- repairs0: the dogfood gate was held red by one long-method lead: the browser command dispatcher (`cli.rb` `browser_turn`, 27 body lines) split into `browser_command` with identical routing (`1dc443cb`). `check MASTER` is PASS, 0 findings (194 measured, 34 intentional fixtures).
- repairs0: the GLM card now preserves repository-specific recovery notes the way the MASTER card does, and MASTER/GLM.md records the sandbox toolchain rebuild recipe (`7921a01f`).
- repairs0: RAILS `stimulus_components_runtime_contract.test.mjs` was red on pristine upstream — `52b12758` moved the conversation log's scroller choice behind `element.matches()`, which the test's fake element did not implement; the stub now answers as the element it stands in for (`1da43614`). Shared JavaScript contracts: 90/90.
- suite0: MASTER 1106 runs, 10531 assertions, 0 failures, 0 errors, 1 skip (the macOS-gated launchd test).
- suite0: RAILS contract suite `test/run_all.rb` green; repligen rake check/test green; BIZ verifier PASS on 8 document pairs.
- checks0: check RAILS 3 findings and check STUDIO 15 findings, ruby_long_method/css_important leads added by the merged December PRs and left to their owners; check OPENBSD PASS 0 findings; check BIZ INCONCLUSIVE 0 findings.
- evidence-gap: the external audit's remaining items keep their named gates: PRs #100–#108 reconciliation (the merged remainder landed), branch protection and rulesets (owner credentials), personal-media rights review, vm23 deployment, DNS/registrar and store acceptance (operator). No publication, no server-side change.

## Convergence workstreams

Tree-owned open entries are tracked in [RAILS](../RAILS/TODO.md), [OPENBSD](../OPENBSD/TODO.md), [STUDIO](../STUDIO/TODO.md) and [BIZ](../BIZ/TODO.md); historical evidence remains here.

Historical owner: `MASTER/convergence.yml` at the recovery baseline. Reconcile against current
`MASTER/constitution.yml`, `MASTER/lib/master/` and their tests; do not claim
that the retired registry exists or mark historical work complete without proof.

The historically missing alert channel is now tracked in [OPENBSD](../OPENBSD/TODO.md#convergence-and-evidence).

### Partial at recovery baseline

- [x] `security_capability_graph` — Capability ownership and least-privilege graph (verified 2026-12-20: `MASTER/lib/master/capability_graph.rb` maps every runtime capability to its owner module, execution boundary and production restriction (`refused`/`restricted`), with `refused_on_production?` least-privilege enforcement and owned_by/at_boundary lookups; `test_capability_graph` 6/179 passes, `check MASTER` PASS 0 findings)
- [ ] `event_replay` — Canonical event vocabulary, provenance and replay
- [x] `task_scoped_prediction` — Keep event prediction streams separate across correlated tasks
- [x] `prediction_evaluation` — Compare contextual event prediction with a shared-stream baseline using walk-forward scoring
- [x] `self_model_calibration` — Measure capability outcomes and confidence calibration from explicit evidence
- [x] `cognition_measurement` — Report workspace activity and saved-state restoration completeness without consciousness claims
- [x] `task_outcome_learning` — Per-target /fix outcome prediction from hashed terminal receipts, scored before learning (verified 2026-12-20: `task_outcome.rb` `predict` scores per-target from ledger receipts; new `score` is prequential — each receipt predicted from priors only, rows carry SHA-256 receipt identities, with a constant-majority baseline — `test_task_outcome` 10/64 passes, `check MASTER` PASS 0 findings)
- [x] `cognition_learning_benchmark` — Prequential outcome benchmark with a no-learning ablation and a constant baseline
- [ ] `browser_proof` — Rendered geometry, accessibility and performance evidence
- [ ] `installation` — One-command host-aware installation and truthful doctor output
- [ ] `structural_craft` — SEAMLESS_INTEGRATION: contextual review for all changes, cause correction, subtraction, owner-based repair scopes, advisory complexity signals and council challenge. Run current-revision tests and live model acceptance before checking.
- [ ] `unified_command_language` — One semantic command surface across CLI web voice and device
- [x] `outbound_http_transport` — Shared outbound HTTP transport pins DNS resolution, bounds response bytes and time, rejects private destinations and never follows redirects with inherited authority (verified 2026-12-10: `RAILS/__shared/app/services/shared/outbound_http.rb` owns the one rule and `RAILS/test/outbound_http_test.rb` proves it on bare Ruby — 44 runs, 136 assertions, zero failures; `Fediverse::Client` rides it)
- [x] `brgen_feed_ranking_deterministic` — Deterministic recency-plus-engagement feed ranking in the dating ranked_for shape
- [x] `master_face_breath` — The live stipple field gathers over 5.2 seconds and retains one deterministic identity carrier (verified 2026-12-10 in real Chromium on this revision: the gather gates motion for 5.2 seconds from session origin, then the idle field settles to the 83ms breath cadence — measured 12 draws per second with every active condition resting; exactly one canvas carries the identity at all three viewports)
- [ ] `master_voice_browser_dsp` — The browser builds the declared character presets - ring-mod aeval shapes, WaveShaper acrusher bits, the asetrate idiom as one modulated-delay shifter
- [x] `master_voice_cooler_default` — Doubler and the room ship on as the default voice; ionosphere, midnight and shortwave are one env var away (verified 2026-12-20 at `0f66ddc3`: `voice_sound.yml` gains `voice_tones` with a default `chorus`+`aecho` chain and three alternates; `voice_shaping.rb` adds `voice_tone`/`voice_tone_chain` reading `MASTER_VOICE_TONE`; `voice_speech.rb` appends the chain after the house EQ/compression/limiter; `master voice-tone [TONE]` shows the effective chain; `test_voice_presets` 12/37 and `test_voice_speech` 11/55 pass, `check MASTER` PASS 0 findings)
- [x] `master_fleet_panel` — The dashboard renders the fleet - sibling health, load and the resource_guard order
- [x] `dilla_corpus_measures` — Sourced J Dilla microtiming, non-four-bar form, Bach/Satie lineage and Donuts sample-source notes are surfaced in the Dilla voice brief without becoming generator settings; exact chord transcription remains a listening gate
- [x] `free_compute_design_of_record` — Provider and model configuration own the available routing and quota defaults; live provider reachability and commercial limits remain measurement-dependent
- [x] `inconclusive_aging` — An INCONCLUSIVE that outlives its operation's review window reopens as FAIL carrying the receipt that first dated it, so tri-state evidence cannot settle into permanent amber
- [x] `constitution_self_budget` — Physical size is an advisory measurement; strict historical audit is opt-in.
- [x] `documentation_completeness` — A public contract is paired with its exact reader-facing document, and the delivery gate requires both paths in the same commit
- [ ] `conversation_quality_replay` — Representative conversations are replayed for answer-first behavior, continuity and interruption quality. Extend the replay to cover adaptive pace and a calm tone, audible processing gaps after short vocabulary or translated phrases, one beginner-level concept per turn, English first followed only by requested languages, no unsolicited repetition or interjections, brief corrections, and prompt interruption without stale playback. Keep transcript meaning and existing voice character; test supported language selection and honest unsupported-language fallback (including Malay), then obtain listening evidence for CLI and web. Apply STRUNK_WHITE and ENGLISH_FIRST; distinguish text, timing, playback and live microphone evidence.
- [x] `generated_asset_freshness` — Fresh CSS builds for all three styled apps, exact Workbox rebuild checks, public precache revision checks, design-token projection, face-runtime contract and agent-contract checks passed off-host. Chromium installed all three rebuilt workers and confirmed offline fallback and private-page cache exclusion on loopback fixtures; real-device acceptance remains separate.
- [x] `fix_interruption_restart` — Interruption, rollback, durable Mission resumption and orphan receipt recovery survive process restart
- [ ] `council_readiness_admission` — Candidate-level consensus protects high-risk repairs without gating deterministic work
- [ ] `law_reload_diagnosis` — Law reload records its reason, resolved root and changed paths before reload semantics are altered
- [x] `external_git_root_boundary` — An authorised external Git root may be observed read-only without local effects crossing into it (verified 2026-12-20: `MASTER/lib/master/external_root.rb` exposes `tracked`/`read_file`/`grep`/`changed` behind `MASTER_EXTERNAL_ROOTS` authorization, running only read-only git commands with no write path; `test_external_root` 8/21 passes including authorized-read-only and unauthorized-refused cases, `check MASTER` PASS 0 findings)
- [x] `cli_session_receipt_observability` — A redacted run-specific receipt exposes the event ledger result without prompt text, tool arguments or raw stdout (verified 2026-12-20: `MASTER/lib/master/receipts.rb` `Ledger#redacted_receipts`/`redacted_summary` emit id, at, tool, target, ok, exit, SHA-256-redacted before/after, output_sha256, verification, subject, intent — no content, args or raw stdout; `master receipts` exposes them; `test_redacted_receipts` 6/28 passes including raw-content redaction and digest preservation, `check MASTER` PASS 0 findings)
- [ ] `interaction_campaign_400` — Exact interaction and fault coverage for the 400-case campaign without mapping unrelated tests
- [ ] `historical_finding_reconciliation` — Remaining historical P01-P11 findings are reconciled against Git history and their live source/test owners
- [x] `redundant_core_require_cleanup` — REDUNDANT_CORE_REQUIRE findings are reviewed and removed only through governed /fix with before/after proof (reconciled 2026-12-10: the REDUNDANT_CORE_REQUIRE detector does not exist in pub6; the require-graph health it chased is owned today by `Scan.cross_tree_dependencies` (run in every /fix integration review) and RAILS' `check_requires_resolve_test`; no such findings exist on the current tree to clean)
- [ ] `master_pair_admin_surface` — Authenticated pairing issue, list, revoke and token-free lifecycle audit

### Evidence outstanding at recovery baseline

- [ ] `voice_local_first` — Local-first speech ladder and real microphone proof
- [ ] `face_semantic_motion` — Large 3D face semantic motion and real-browser/device proof
- [ ] `personal_companion` — Resident voice-first phone companion
- [x] `master_current_revision_acceptance` — Focused MASTER source, law, CLI, media and recovery suites on one compatible Ruby revision (verified 2026-12-10 on this revision: the complete MASTER suite ran green on one compatible runtime — Ruby 3.2.6 with zsh 5.9, libvips 8.18.1 and Nokogiri present in the sandbox — 872 runs, 8,064 assertions, zero failures, errors or skips, including the media (libvips) and browser/compare tests that the earlier receipts had to skip or leave red on missing dependencies; the one standing red the run exposed (readiness refusal had lost its /redeploy gate hints) was repaired in the same run)
- [ ] `master_cli_latency_and_input` — CLI boot, first token, completed reply, memory and input responsiveness are measured on supported hardware
- [ ] `law_baymard_acceptance` — Law parity and Baymard UX gates on the supported toolchain
- [ ] `whole_repository_fix` — One genuine four-report /fix over MASTER, RAILS, OPENBSD and STUDIO with BIZ document review
- [ ] `shared_checkout_concurrency` — Shared-checkout lock ownership, interruption cleanup and path-scoped commit remain safe with another writer
- [ ] `rendered_accessibility_acceptance` — Rendered geometry, accessibility tree, keyboard, VoiceOver/NVDA and human task evidence
- [ ] `rendered_design_threshold_calibration` — Design thresholds are calibrated on measured rendered surfaces rather than treated as universal constants

## Capability gaps

Tree-owned open entries are tracked in [RAILS](../RAILS/TODO.md) and [STUDIO](../STUDIO/TODO.md); historical evidence remains here.

Historical owner: `MASTER/data/gaps.yml` at the recovery baseline, absent from pub6. Picked items are not automatically accepted.

- [ ] `master_fleet_health` (picked) — dashboard sees only its own container - the three sibling apps sharing the 1GB box are invisible
- [ ] `master_face_soothing` (picked) — the face has no stillness of its own - flash-class canvas filters, hard chrome, zero breath; operator asks for visually appealing and soothing
- [ ] `master_voice_dsp_lanes` (picked) — the browser voice cannot build the declared character presets - aeval, acrusher and the asetrate/atempo idiom are server-only, so an enabled preset makes terminal and face two voices under one name again
- [ ] `master_voice_cooler` (picked) — every character preset is disabled and the room is dry - the default voice carries no DSP character at all; operator asks for way cooler via digital sound processing and FM modulation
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
- [ ] `UX041` — Meaningful exit codes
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

- [ ] Record provider, model, route and assigned role. — none
- [ ] Record model admission status and evidence. — none
- [ ] Record constitution and prompt digests. — none
- [ ] Record input and output token counts when available. — none
- [ ] Record latency and reported inference cost. — none
- [ ] Record fallback origin and reason. — none
- [ ] Record evidence digests and verification references. — none
- [ ] Validate provenance against the receipt schema. — none
- [ ] Distinguish unavailable metadata from measured zero values. — none
- [ ] Redact credentials, private prompts and sensitive provider metadata. — none
- [ ] Derive model performance statistics from existing receipts. — none

### 03 — Structured model output

- [ ] Define strict contracts for ballots, proposals, critiques and synthesis. — none
- [ ] Use schema-constrained decoding where supported. — none
- [ ] Validate responses independently of provider guarantees. — none
- [ ] Reject malformed JSON, duplicate keys and unexpected fields. — none
- [ ] Validate constitutional citations against actual law IDs. — none
- [ ] Validate evidence references against observed receipts. — none
- [ ] Reject fabricated verification claims. — none
- [ ] Detect unexpected control tokens and malformed tool calls. — none
- [ ] Add bounded structured-output repair attempts. — none
- [ ] Extend admission probes with adversarial format tests. — none
- [ ] Keep language conformity separate from structural validity. — none
- [ ] Preserve multilingual content, quotations and localization. — none
- [ ] Reject Unicode-script heuristics as language detection. — none
- [ ] Never derive PASS from model assertions alone. — none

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
