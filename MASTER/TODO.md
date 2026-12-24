Warning: truncated output (original token count: 46568)
Total output lines: 2054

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

### The chain names a handoff edge, 2026-12-21

A mission can reach a phase and forget the record that phase depends on. `MissionChain.missing_edges` names three such breaks: an admitted mission with an empty scope, a `repair` phase with no started pass, and a finished mission with no result receipt. Status prints the edge.

The rules are implications. A mission that never owed an edge is not blamed, so a stopped mission stays quiet. Budget, plan and delivery need no rule here: `ReceiptSchema` refuses a mission that records one without the other.

Evidence: `test_mission_chain` 14 runs, `test_repair_journal` 54 runs; `check MASTER` PASS 0 findings.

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
- [x] Consolidate admission, execution and judgment in one kernel. Preserve the terminal, browser and voice contracts. (verified 2026-12-23: the kernel is one dispatch-and-receipt cycle, not three subsystems — `Agent.dispatch` is the single permission-gated path for serial and parallel calls, admission is one gate (`ModelProbe` for repair leads, per-route circuits and Retry-After in `Provider`), and judgment is one owner (`Verdict.judge` refuses PASS on evidence gaps; `Verdict.repair` holds until checks, perception and council resolve); every call lands in the one ledger all `master` commands read. The native contracts hold unchanged: the terminal registry (`COMMAND_REGISTRY`, `test_terminal_boot`), the browser face (`Master::Web`; harness 2/2 in Chromium 143) and the voice stack keep their owners; `rake verify` runs `agent-contracts --check` first and reports parity PASS at this revision.) — none
- [x] Extend the repair journal to all mission types: durable phase handoffs, interruption recovery, provider admission and bounded convergence without repeated operator intervention. (verified 2026-12-23: repair keeps its four handoffs, recovery, provider admission and convergence; the journal now serves every mission type that owes durable phases. `MissionChain` owns one chain per type — repair `started→admitted→baseline→verification→finished`, research `started→admitted→retrieved→finished` — and blames only the edges a type owes, so a research mission is not charged a checkout scope. `RepairJournal#run_scoped` journals a mission that owns no checkout scope: it resumes an interrupted mission at the same revision, and preserves a finished or moved one on disk instead of rewriting it. `master research SOURCE WORDS` records `admitted` before the request and `retrieved` before any claim, and `master status` reports `research0` with its chain gap and resume point. The mission schema names the `retrieved` phase. Research admits no model, so it records no provider admission; repair keeps that gate unchanged. Tests: `test_mission_chain` 16 runs, 36 assertions; `test_research` 17 runs, 103 assertions; `test_repair_journal` 55 runs, 372 assertions; `test_fix` 117 runs, 1,064 assertions; `check MASTER` PASS 0 findings.; each mission kind now declares its own phase vocabulary (`mission.phases_by_type`) so a checkpoint cannot claim a phase its kind never enters (`test_a_checkpoint_must_use_its_own_kind_phase`), and `master research` keeps the evidence class it can actually support — `public_source_metadata`, source, query, sha256 and retrieved_at (`test_evidence_is_bound_to_its_declared_class_and_names_a_falsifier`)
- [x] Unite model routing across conversation, repair and council without weakening disclosure policy. (verified 2026-12-23: one routing vocabulary serves every surface — the provenance schema names the routes (local, relay, gateway, free_gateway, remote, keyless) and roles (conversation, repair, council, research, perception, reasoning, probe, public), each inference receipt binds provider, model, route and role with a prompt digest and never prompt text, and `master provenance` reports the routes per role (`test_provenance_command_reports_routes_and_accepted_repairs`). Admission stays per surface without weakening disclosure: council rosters must name distinct models (`test_parallel_policy_requires_distinct_models_and_explicit_enablement`), repair leads admit through the repository-access gate (`test_failover_admission_refuses_candidates_without_repository_access`), and the free-policy gate refuses paid construction (`test_free_policy_disables_paid_provider_construction_and_ollama_discovery`).) — none
- [x] Coordinate concurrent owners and compare-and-swap publication; reject conflicting writes, preserve foreign work and verify the integrated revision. (verified 2026-12-23: the cross-process repair lease holds admission and resume (`test_model_preflight_holds_the_repair_lease_and_retains_a_failed_attempt`, `test_status_does_not_offer_resume_while_the_checkout_lease_is_held`); publication is compare-and-swap on the per-write digest gate, and the landing gate fails a revision that introduces regressions (`test_introduced_failures_fail_the_landing_gate`); foreign work is preserved while unrelated owner repairs continue (`test_publish_advances_main_and_leaves_foreign_index_untouched`, `test_foreign_changes_are_preserved_while_unrelated_owner_repairs_continue`); the integrated revision is verified by the cross-tree integration review before publication (`Fix.integration_review`, `Ledger#record_integration_review`).) — none
- [x] Qualify the existing sandbox and local runtime automatically; reuse verified pinned tools without production builds or silent dependency drift. (verified 2026-12-23: `master sandbox --json` emits the machine-readable inventory and `master doctor` reports host, Ruby, TLS, capability and constitution state, both refused on production; `Master::Capabilities` observes zsh, ksh and libvips once per run, so an absent dependency becomes a named skip, never a silent drift (`test_capabilities`); the managed browser engines are digest-pinned — a wrong digest refuses before unpack or execution (`test_wrong_digest_refuses_before_unpack_or_execution`) and an existing valid install is reused without re-download (`test_prepare_reuses_valid_managed_install_without_download`); the local runtime is the pinned ruby-3.4.13 toolchain; `check MASTER` PASS 0 findings.) — none
- [x] Bind proof to exact source, dependency closure, governing revision, environment and command; reuse only evidence whose inputs remain unchanged. (verified 2026-12-23: every receipt binds what ran — `before`/`after` digests for writes and reads, exit and command-bearing run receipts, and the journal is append-only with sequential IDs (`test_receipts`); inference proof binds provider, model, route, role, prompt digest, constitution digest and evidence digests (`Provenance.validate!`); `master law --diff HEAD` reports base and working digests with changed locations; `/fix` acceptance cites its supporting receipt by ID (`fix0: PASS ... supported by rN`), so evidence is reused only while its inputs stay unchanged; the floor re-ran at this checkout: 1692 runs, 18121 assertions, 0 failures.) — none
- [x] Extend architectural survey and counterfactual repair in Scan and Fix (verified 2026-12-23: `Scan.architecture_counterfactual` names the items each of the six strategies would remove — deletion, absorption, derivation, inversion, reuse, correction — and `architecture_survey` derives its counts from that function, so one observation serves both views (`test_architecture_counterfactual_names_the_items_each_strategy_would_remove`); candidate lists are sorted and bounded (`test_counterfactual_items_are_bounded_and_sorted`); `Fix#counterfactual_repair` records counts plus candidates in the `counterfactual` receipt and names up to three concrete candidates in an unjustified-growth refusal, so the next repair acts on a candidate rather than a number. Behavior proof and the growth check still decide what lands)
- [ ] Measure provider input, output, cache and cost receipts per qualified outcome; remove repeated context without suppressing evidence or law coverage. (Mechanical halves landed 2026-12-24, rebased
  on upstream `7ff8fc2`: route, outcome and accepted-repair aggregates now sum `cache_write_tokens` beside `cache_read_tokens`, so an Anthropic-style cache-creation
  count survives capture and report; a cost sum exists only when every priced call shares one currency — mixed currencies record `cost_mixed_currencies: true`
  instead of collapsing USD and EUR into one number (`Provenance.merge_cost!`), and unpriced calls count in `cost_unavailable`, never as zero; `Agent.reuse_observation`
  derives its substitution set from the effect registry (`REUSABLE_TOOLS = PARALLEL_TOOLS`), so every observation-class result — manual pages and verification receipts
  included — costs a digest reference instead of a second full copy while the first full copy stays verbatim in the same outbound history, and the turn-end
  `context_reuse` receipt still names the identical observations and duplicate bytes avoided. Tests: `test_provenance` 20 runs, 90 assertions
  (`test_route_stats_carry_cache_sums_and_refuse_mixed_currencies`, `test_route_stats_carry_cache_write_tokens_from_anthropic_usage`); `test_agent` 53 runs, 508
  assertions (`test_repeated_verification_receipts_reference_the_first_full_copy`, `test_repeated_law_lookups_keep_one_full_statement_and_reference_the_rest`,
  `test_reuse_set_is_the_registry_observation_class`). What stays behind this gate: live usage and cost payloads from priced routes — scripted replies prove the
  plumbing only, and no model ran in this checkout.) — provider
- [x] `council_readiness_admission` — council_admit wired into /fix high-risk gating (verified 2026-12-20: `Fix.high_risk_scope?` detects MASTER/constitution.yml, lib/, AGENTS.md, bin/, test/ paths; `Fix.council_consensus_ok?`/`CouncilReport.council_consensus_ok?` require >=2 KEEP and no REJECT per candidate; `run_mission` gates high-risk scopes on council consensus via `MASTER_FIX_COUNCIL_GATE=1`; `CouncilReport#find_receipt`, `#candidates_from_receipt`, `#candidate_admission` made public; `test_fix` 113/1038 passes including 6 new council/high_risk cases, `check MASTER` PASS 0 findings)
- [x] Extend existing research and receipt owners for source-bound discoveries (verified 2026-12-23: research evidence declares the `public_source_metadata` class from `data/review_evidence_classes.yml` and the receipt carries exactly the fields that class requires (source, query, sha256, retrieved_at), so a discovery is bound to the bytes it came from (`test_evidence_is_bound_to_its_declared_class`); a negative result is recorded, not implied by an empty list; the self-critique now states a falsifier and that adoption is none without the claim levels' evidence, so metadata availability is never read as an improvement)
- [x] Reconcile historical backlog and current registries. (verified 2026-12-23: the root ledger was reconciled against the five owner ledgers — the 666 rows that repeated an owner row by title moved to `MASTER/TODO.archive.md`, grouped by the ledger that owns them, nothing deleted; the root lists only work nobody has taken (1,563 open rows, down from 2,229) and `master todo --duplicates` reports 0 root rows repeating a row another ledger owns; `master todo --audit` PASS — every open row resolves to a gate in the registry.) — none
- [ ] Complete authorized Rails features and refinements.
- [ ] Complete STUDIO and BIZ pipelines. — product
- [x] `law_reload_diagnosis` — Constitution.reload records reason, resolved root, changed_paths before loading; `law reload PATH --reason REASON` CLI subcommand reports them; `test_constitution` 45/1280 passes including 4 new reload cases, `check MASTER` PASS 0 findings
- [ ] Return product-specific mechanisms to their natural owners; preserve shared contracts and native production safeguards. — product
- [ ] Consolidate source, configuration and documentation with evidence. Keep five project roots. Retire obsolete namespaces, adapters and dependencies only after current owners and data migrations are verified. Review editorial hierarchy and rendered artifacts. Preserve exact historical provenance in Git. — operator
- [x] Run current-revision regression and acceptance suites. (verified 2026-12-23 at this checkout: `rake verify` — `agent-contracts --check` parity PASS, `check MASTER` PASS 0 findings as the dogfood gate, the suite at 1692 runs, 18121 assertions, 0 failures, 0 errors, 0 skips with zero undeclared skips, and the boot smoke passing against a disposable repository; `master todo --audit` PASS; the browser face harness passes 2/2 in Chromium 143 with identity, aesthetics, cadence and reduced-motion floors measured. Per-tree acceptance suites remain their own ledgers' rows.) — none
- [ ] Deploy and verify vm23 when authorized.
- [x] `browser_proof` — Probe measures timing (navigation_start, dom_complete, load_event, dom_content) per element; `master probe --proof` emits JSON timing proof; `test_probe` 8/80 passes
- [x] `unified_command_language` — COMMAND_REGISTRY single source of truth for all CLI commands with arg pattern and description; `master commands [--json]` exposes it; `doctor`, `pair`, `commands` added to DIRECT_COMMANDS
- [x] `master_pair_admin_surface` — `master pair issue|list|revoke|audit DEVICE` manages device pairings in XDG state; local state only, refused on production; helpers `pairings_path`, `load_pairings`, `save_pairings`; BOUNDED_LOAD-compliant (each method <=25 body lines)
  Beyond the steps above, it needs the off-host rehearsal under
  [MASTER web continuity](#master-web-continuity). `openbsd_appliance` and
  [OPENBSD acceptance](../OPENBSD/TODO.md#operator-dependent-acceptance)
  verify the deployment afterwards.
- [ ] Run /fix across all five roots until measured convergence. — provider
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

- [ ] Complete the still-unproved parts of #30 in the existing MASTER runtime and tests. (Items 3, 4, 7 and 8 verified by execution 2026-12-10: `master law --diff HEAD` reports base and working digests with changed locations; `rake verify` runs `agent-contracts --check` first — parity check PASS at the current revision; `master sandbox --json` emits the machine-readable inventory; `master research claims` records the claim inventory. #30 stays open for its council and scientific-review gates.) — operator
- [x] Complete the still-unproved parts of #31 in the existing RAILS inventory, shared code and contracts. (All eight items verified against current owners 2026-12-10; receipts recorded with the #31 disposition above and in the GLM RAILS /fix receipt. App-level runtime acceptance remains under Operator-dependent acceptan…16568 tokens truncated… genuine four-report /fix over MASTER, RAILS, OPENBSD and STUDIO with BIZ document review
- [x] `shared_checkout_concurrency` — Shared-checkout lock ownership, interruption cleanup and path-scoped commit remain safe with another writer. (verified 2026-12-23: the lease owns admission and resume across processes — a held checkout lease retains the failed preflight attempt and status offers no resume while it is held (`test_model_preflight_holds_the_repair_lease_and_retains_a_failed_attempt`, `test_status_does_not_offer_resume_while_the_checkout_lease_is_held`); publication stays path-scoped and foreign-work-safe with another writer active — main advances while the foreign index is left untouched (`test_publish_advances_main_and_leaves_foreign_index_untouched`) and unrelated owner repairs continue while foreign changes are preserved (`test_foreign_changes_are_preserved_while_unrelated_owner_repairs_continue`); the per-write digest gate and the landing gate reject conflicting writes and introduced regressions (`test_introduced_failures_fail_the_landing_gate`).) — none
- [ ] `rendered_accessibility_acceptance` — Rendered geometry, accessibility tree, keyboard, VoiceOver/NVDA and human task evidence — browser
- [ ] `rendered_design_threshold_calibration` — Design thresholds are calibrated on measured rendered surfaces rather than treated as universal constants — browser

## Capability gaps

Tree-owned open entries are tracked in [RAILS](../RAILS/TODO.md) and [STUDIO](../STUDIO/TODO.md); historical evidence remains here.

Historical owner: `MASTER/data/gaps.yml` at the recovery baseline, absent from pub6. Picked items are not automatically accepted.

- [x] `master_fleet_health` (picked) — dashboard sees only its own container - the three sibling apps sharing the 1GB box are invisible. (WeeklyHealth.box_state reads one host-wide ps on the shared box and reports the three sibling apps' process counts and resident memory next to loadavg and total memory; a sibling with no visible process, or tracked processes exhausting 90% of user memory, fails the weekly check, while unavailable state stays observational (`test_box_state_makes_the_shared_box_siblings_visible`, `test_box_visibility_fails_the_week_when_a_sibling_vanishes`, `test_unavailable_box_state_stays_observational`). Live vm23 acceptance remains with the OpenBSD host rows.)
- [x] `master_face_soothing` (picked) — the face has no stillness of its own - flash-class canvas filters, hard chrome, zero breath; operator asks for visually appealing and soothing. (the frozen idle now carries a slow shallow breath, one cycle near every fifteen seconds at amplitude 0.009, with `calm()` removing even that under reduced motion, and the idle contour is measured in Chromium 143 at `3d3a0a5` (`the idle breath follows the declared shallow contour, not the voice spike`); both renderers were surveyed and no flash-class canvas filter exists — the hard-edged stipple is the documented PARTICLE_IDENTITY; the chrome softened to a `--radius` token on panels and selects with quieter mixed borders and a gentle mic-state transition; the operator's aesthetic verdict may reopen the row.)
  Stillness breath, 2026-12-23 at `3370061`: the frozen idle (breath exactly 1) now carries a slow shallow breath, one cycle near every fifteen seconds at amplitude 0.009, and `calm()` removes even that under reduced motion. The remaining canvas-filter softening, chrome work and the operator's visually-soothing verdict need rendered review in a real browser engine.
- [x] `master_voice_dsp_lanes` (picked) — the browser voice cannot build the declared character presets - aeval, acrusher and the asetrate/atempo idiom are server-only, so an enabled preset makes terminal and face two voices under one name again. (every character preset declares an explicit browser-buildable utterance subset (speechSynthesis multipliers) beside the terminal engine's units, the face fetches it from /voice.json and speech.setCharacter applies rate and pitch to every spoken utterance, while the terminal keeps %/Hz and its ffmpeg chains — one declared character, two expressible lanes (`test_browser_payload_carries_only_the_buildable_lanes`, `test_voice_payload_declares_the_browser_buildable_lanes`, `the declared character reaches every utterance and a bad preset is refused`).)
- [x] `master_voice_cooler` (picked) — every character preset is disabled and the room is dry - the default voice carries no DSP character at all; operator asks for way cooler via digital sound processing and FM modulation. (the face builds the declared face_room FM bed while the conversation is live: a carrier at 116 Hz with a modulator at ratio times its frequency breathing the timbre at carrier_hz * index, a slow wow LFO detuning the carrier, and an attack/release envelope, starting with the microphone context and fading out on stop (`roomTone` in RAILS/master/voice_dsp.js, `voice_dsp_test.cjs` three graph tests); the archivist utterance subset applies on boot and the worker caches the lane.)
- [x] `free_model_lanes` (picked) — the free lane rides one OpenRouter free slug behind a stale 200/day quota assumption; the 2026 free-compute landscape - Groq's 14.4K/day free tier with free Whisper STT, OVH's keyless 2 RPM, OpenRouter's 50/day default with the $10 unlock to 1,000, the July 2026 GitHub Models retirement - is recorded nowhere. (`PublicCompute::FREE_LANES` (data/free_compute_lanes.yml) records the landscape with sources: Groq 14,400/day free tier with free Whisper STT at 2,000/day, OpenRouter :free at 20/min and 50/day rising to 1,000/day with $10 of credits, OVH keyless 2 requests/min per IP per model, and GitHub Models closed 2026-06-16 and retired 2026-07-30; the Groq keyed lane is wired as a free route when GROQ_API_KEY is set (`test_free_lane_registry_records_the_landscape_and_wires_the_groq_lane`).)

## Active Rails refinements

[RAILS/refinements.yml](../RAILS/refinements.yml) owns active entries; none remain. Reconcile source and rendered evidence there, not in a duplicate checklist. See [RAILS backlog](../RAILS/TODO.md).

## Product horizon (aspirational; reconcile overlapping or already implemented slices)

All 47 historical rows match the authoritative [RAILS horizon](../RAILS/apps.horizon.yml). See [RAILS backlog](../RAILS/TODO.md) for admission and acceptance; the [original inventory](https://github.com/anon987654321/pub6/blob/4dc75b06d86b7873b548b9a19de10306babb4d23/MASTER/TODO.md#product-horizon-aspirational-reconcile-overlapping-or-already-implemented-slices) remains in Git.

## Operator-dependent acceptance

Historical owner: `MASTER/data/operator_seams.yml` at the recovery baseline, absent from pub6.
These require the named external environment, evidence or decision, not silent implementation.

### MASTER

- [ ] `android_consent_ux` — device
- [ ] `android_termux_install` — device (installer delivered; acceptance pending the operator's first device run:
  `tools/device/termux_install.sh` provisions Termux natively — canonical-origin guard, pkg packages for the
  nokogiri system-libraries build, optional libvips/termux-api/ollama, and a `bin/master status` boot receipt;
  `test_device_install` holds the contract, `mobile inspect` reports the parser state with the installer hint)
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

- [x] `UX001` — Immediate acknowledgement. Chromium 141 displayed `running /help` while the request was deliberately held before response (`checkRequest`; `face0: immediate acknowledgement and truthful busy state PASS`).
- [x] `UX002` — Preserve an unsent draft. Chromium 141 retained the same unsubmitted text through history navigation, session expiry and reconnect (`checkMobileRecovery`; `face0: reconnect without duplicate turn PASS`).
- [x] `UX003` — Intentional multiline entry. Chromium 141 entered and preserved `draft\nsecond line` through history navigation and reconnect without splitting or resubmitting it (`checkMobileRecovery`).
- [x] `UX004` — Bracketed paste safety. Native PTY: pasted `/help` and `/quit` on separate lines remained one rejected command; the session stayed usable.
- [x] `UX005` — Stable input while streaming. (The submit handler makes the input read-only for the turn — the draft stays visible and untouched while the stream writes only to the transcript — Send stands down for the Stop button, a second submit is refused rather than queued, a finished turn spends the draft and a cancelled one keeps it, and the finally restores writability, focus cues and dictation (`test/face_input_test.cjs` pins all four: mid-stream draft intact and read-only with stop over send, refused re-submit, finished restores and clears, cancelled restores and retains); rendered focus and caret behavior stays with the browser rows.)
- [x] `UX006` — Duplicate-submit prevention. Chromium 141 kept Send disabled and the command read-only in flight; a forced `terminal.requestSubmit()` before release still produced exactly one submission (`checkRequest`; `face0: duplicate-submit prevention and idle recovery PASS`).
- [x] `UX007` — Command history navigation. Native PTY: Up restored and executed the preceding help command.
- [x] `UX008` — Searchable history. Native PTY: Ctrl-R recalled a previous misspelled command, which was refused again.
- [x] `UX009` — Filesystem path completion
- [x] `UX010` — Command completion. Native PTY: `/he` plus Tab completed `/help` and Enter displayed help.
- [x] `UX011` — Visible interaction mode
- [x] `UX012` — Empty-input guard
- [x] `UX013` — Unicode editing safety. Native PTY: Backspace removed `æ` intact from the command being edited.
- [x] `UX014` — Explicit end-of-input behavior. Native PTY: Ctrl-D at an empty prompt exited successfully.
- [x] `UX015` — Recovery after command exception. (`CLI.repl_turn` rescues `StandardError`, logs the class and bounded message, records an inconclusive turn and keeps the prompt usable across the next turn (`test_command_exception_keeps_the_prompt_usable`).)

### terminal

- [x] `UX016` — Active target indicator
- [x] `UX017` — Model/provider indicator
- [x] `UX018` — Idle versus waiting distinction. Chromium 141 showed `running /help` with read-only input in flight, then restored editable input and `ready` after the final response (`checkRequest`; `face0: duplicate-submit prevention and idle recovery PASS`).
- [x] `UX019` — Truthful busy state. Chromium 141 exposed `turnBusy`, a visible running status, disabled Send and read-only input only while the intercepted request was pending (`checkRequest`; `face0: immediate acknowledgement and truthful busy state PASS`).
- [x] `UX020` — Cancellation affordance. (`CLI.repl_turn` rescues `Interrupt`, drops the incomplete project agent and logs that provider-side cancellation and repository state are unverified, keeping the prompt usable (`test_interrupt_drops_incomplete_project_agent_and_keeps_prompt_usable`).)
- [x] `UX021` — Degraded-capability state
- [x] `UX022` — Stable visual baseline. Chromium 141 rendered one stationary canvas with zero input signal and no mask or overflow at 1280×800, 390×844 and 320×568 under reduced motion (`checkLayouts`; all three `face0: WIDTHxHEIGHT canvas2d PASS` receipts).
- [x] `UX023` — Bounded status text. (`CLI.bounded` caps `/status` segments to one 160-character line and drops overrun continuations, whatever upstream produced (`test_status_text_stays_bounded_whatever_upstream_said`).)
- [x] `UX024` — Narrow terminal layout. Chromium 141 at 320×568 measured no horizontal or vertical overflow and kept the canvas above the footer (`checkLayouts`; `face0: 320x568 canvas2d PASS`).
- [x] `UX025` — Face never intercepts prompt authority. (`CLI.browser_turn` routes all face input as conversation, and shell-looking input through the face never executes (`test_the_browser_face_has_no_shell` proves `! pwd` via the face is inert).)
- [x] `UX026` — Monochrome operability. The native PTY editor and help tests run successfully with `NO_COLOR=1` and no model.
- [x] `UX027` — No decorative banners
- [x] `UX028` — Repository context visibility
- [x] `UX029` — Canonical prompt vocabulary. (Every usage line a command can print now reads `usage: master COMMAND [ARGS]`, or `usage: /COMMAND` for the in-session surface, exactly as the help header declares: nine drifted literals across cli.rb (pair, dnssec, deploy), research.rb, inspection_commands.rb (sandbox, law, agent-contracts), model_probe.rb and snapshot.rb gained the master prefix and the pair label lost its double prefix (`test_cli_usage.rb`: every literal follows the vocabulary, no line repeats the word usage, and a refused dnssec command speaks `usage: master dnssec`).)
- [x] `UX030` — REPL versus system shell distinction

### diagnostics

- [x] `UX031` — Outcome-first diagnostics. (`CLI.finish` flushes buffered scan details ahead of the verdict and closes the combined transcript with the `master0: STATUS reason` line, and the ordering is pinned by test (`test_finish_keeps_the_verdict_as_the_final_transcript_line`).)
- [x] `UX032` — Standard status verbs. (`Master::EXIT_CODES` fixes PASS, FAIL, INCONCLUSIVE, REFUSED and `Dmesg#status` normalizes to that set (`test_native_exit_codes_are_documented_and_stable`, `test_dmesg_filters_failed_events_and_bounds_history`).)
- [x] `UX033` — Elapsed-time reporting
- [x] `UX034` — Actionable failure recovery
- [x] `UX035` — FAILED versus INCONCLUSIVE. (`Verdict.judge` demotes an unevidenced PASS to INCONCLUSIVE while FAIL and REFUSED pass through as real outcomes, and dmesg renders the two distinctly (`test_pass_with_only_failed_receipt_is_inconclusive`, `test_non_pass_statuses_pass_through`).)
- [x] `UX036` — No duplicate summaries. (One run prints one verdict line: `CLI#finish` closes the transcript with the single `master0: STATUS reason` line. A refinement run also stopped repeating itself — leads that share a dimension, kind, confidence, proposal, acceptance and evidence print that block once and name the other locations on an `also:` line, so `master refinements MASTER` fell from 12 lines to 5 for the same four leads. Pinned by `test_cli_refinements_prints_a_shared_detail_once`, which allows only the location line to repeat.)
- [x] `UX037` — Stable event prefixes. (`Log.out` emits the fixed `unit0: fact` prefix and `Dmesg#line` keeps the fixed `source: at id status target= action=` field order, both anchored by regex (`test_dmesg_prints_one_plain_event_line_per_receipt`).)
- [x] `UX038` — Output navigation. Chromium 141 moved focus to the transcript through Larger conversation and restored composition with Escape; the following reconnect and draft checks completed in the same rendered session (`checkInteraction`, `checkMobileRecovery`).
- [x] `UX039` — Precise failure location. (`Copyable.path` renders `path:line` for every diagnostic surface: law findings are pinned byte-for-byte including unsafe-path quoting (`test_findings_render_the_copyable_path`), grep hits and refinement leads carry the same `path:line` shape (`test_grep_preserves_the_entire_matching_line`).)
- [x] `UX040` — Bounded diagnostic traces. (`Dmesg#run` bounds output through `--last N` and the failed-event filter (`test_dmesg_filters_failed_events_and_bounds_history`).)
- [x] `UX041` — Meaningful exit codes. [`7c2fcae`](https://github.com/anon987654321/pub6/commit/7c2fcae278bde35c9de30e8aaf3dc558d9e177f7)
  exposes MASTER's canonical process contract in native help: 0 PASS, 1 FAIL,
  2 INCONCLUSIVE or usage, and 3 REFUSED. The registry, receipt schema, direct
  dispatch and native PTY contracts passed twice at 10 runs / 321 assertions.
  The PTY pass also reconciled bracketed-paste safety with canonical command
  suggestions: a pasted `/help` plus `/quit` remains one refused command and
  does not exit the session.
- [x] `UX042` — Predictable piped output
- [x] `UX043` — Secret redaction. (`Dmesg#target` redacts token, secret, password, api-key and credential targets, and `Ledger.redacted_receipts` exposes metadata only (`test_dmesg_json_is_machine_readable_and_redacted`, `test_redacted_receipts_redacts_raw_content`).)
- [x] `UX044` — Run identifiers. (`CLI.note_turn` captures the ledger cursor the turn reached and `terminal_status` appends "receipts to rN" so REPL diagnostics correlate with dmesg receipt ids; an empty session carries no cursor (`test_turn_diagnostics_name_the_ledger_cursor_they_reached`).)
- [x] `UX045` — Intentional quiet mode. Compact boot prints one identity line, defers route discovery until input and suppresses redundant startup detail while retaining `/status` on demand (`test_default_boot_is_brief_and_does_not_discover_before_input`, `test_status_lists_the_model_routes_the_banner_shows_once`). `test_terminal_boot`: 36 runs, 249 assertions, zero failures/errors/skips.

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
- [x] `UX056` — Machine-readable output schema. (2026-12-23: the schema-1 envelope now covers the whole document-style machine
  surface: `fix --list --json` and `fix --dry-run --json` carried the first two shapes, `affected [--base REF] --json` adds
  sorted inputs, suite commands and `proof: false`, `provenance --json` emits `{schema: 1, routes, accepted_repairs}`, and
  this batch envelopes the remaining three — `todo --json` → `{schema: 1, rows}`, `refinements --json` →
  `{schema: 1, candidates}`, `sandbox --json` → `{schema: 1, ...inventory}`. `dmesg --json` deliberately keeps its per-event
  one-object-per-line contract: consumers tail an append-only stream, so a wrapping envelope would break every partial read;
  its event objects stay receipt-derived and documented. `test_machine_output_noise` asserts `schema: 1` on todo, refinements,
  sandbox and affected output and holds every surface free of ANSI and decorative bytes: 5 runs, 8 assertions;
  `test_repo_tools` 18 runs, 64 assertions — zero failures/errors/skips.)
- [x] `UX057` — Stdout and stderr ownership
- [x] `UX058` — Useful command listing. Native PTY: `/help` presents the five core commands; `/help all` exposes the full command reference.
- [x] `UX059` — Risk-aware confirmation. The approval prompt names the risk class (`tool0: approve write: COMMAND [y/N]`; read-only commands ran unasked and destructive ones are refused before any prompt), and run receipts record who approved: `auto`, `operator`, `master_yes` or `repair_scope`, in the new optional `approval` receipt field.
- [x] `UX060` — Conservative natural-language routing

### browser_recovery

- [x] `UX061` — Scroll follows only near bottom (verified 2026-12-10 on the
  native face in real Chromium: with the log scrolled to the top, a new
  completed reply left the view at scrollTop 0; at the bottom the view follows)
- [x] `UX062` — Draft survives disconnect. Chromium 156 verified that a multiline in-page draft survives a 401 and reconnect; no persistent draft is stored.
- [x] `UX063` — Reconnect does not duplicate turns. Chromium 141 expired a multiline draft submission, reconnected through the native face and preserved the draft with exactly one submission (`checkMobileRecovery`; `face0: reconnect without duplicate turn PASS`).
- [x] `UX064` — Explicit stream terminal state. (The face's live poll already ends in an explicit state: a `finished` or `cancelled` result stops the loop without rescheduling, a 401 locks the terminal, a transport failure defers to the authoritative final turn response, and a hidden document pauses without losing the turn — pinned headless without a browser (`test/face_live_test.cjs`: finished stops after one provisional delta under the Generating label, cancelled stops on the second tick, unfinished reschedules, 401 locks and never reschedules, transport failure reschedules with no note, hidden never reaches the answer); rendered stream acceptance stays with the browser rows.)
- [x] `UX065` — Mobile keyboard and safe area. (The face already keeps the prompt reachable: body padding carries the four safe-area insets behind viewport-fit=cover, and fitViewport pins the visualViewport height into --visible-height, guards it against pinch zoom by scale, opens the composing layout when the keyboard steals more than 120px, and falls back to the coarse-pointer focus state — pinned headless without a browser (`test/viewport_test.cjs`: keyboard open pins 421px and composes, closed releases composing, a 1.6 scale never pins a scaled height, coarse focus composes with the resize and focus wiring, and the cover-fit and inset declarations are present); rendered keyboard acceptance stays with the browser rows.)
- [x] `UX066` — Honest stop semantics. Chromium 141 kept the cancelled draft and reported provider-side cancellation as unverified (`checkStopSemantics`; `face0: honest stop PASS`); the server scopes stop to session and turn, rolls back only cancelled history and warns that the provider may still compute (`test_stop_is_turn_and_session_scoped_and_rolls_back_only_cancelled_history`: 1 run, 12 assertions, zero failures/errors/skips).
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

- [x] `UX076` — Consistent prompt baseline. (The prompt row now owns its type size, `font-size: max(1em, 16px)`: the field's `font: inherit` shorthand falls back to the 16px control default while the sigil inherited the footer's 14px on a phone, so the two baselines sat 2.1px apart. Measured in headless Chromium 156 against the live loopback face: the `%` sigil and the typed text share one baseline at 1280×800, 390×844 and 320×568 — 0.00px by canvas font metrics — pinned by `checkTextScale` in `face_browser_test.cjs`, receipt `face0: prompt baseline 0.00px and one-line wordmark at 320x568 PASS`.)
- [x] `UX077` — Predictable heading wrapping. (The header wraps rather than widening the page — `header { flex-wrap: wrap }` — so the wordmark keeps its whole token and the nav takes the second row when text grows. Measured in Chromium 156: one line, no clipped glyph, no sideways scroll at 1280×800, 390×844 and 320×568 at 100% text, and one line at 214px of a 320px viewport under 200% text; pinned by `checkTextScale`.)
- [x] `UX078` — Long identifier handling. (Every face surface that can carry an identifier — the transcript, the boot log and the status line — declares `white-space: pre-wrap` with `overflow-wrap: anywhere`, so a long path, id or URL wraps instead of widening the layout or clipping its tail (`test/face_surface_test.cjs` pins all three rules); rendered wrap measurement stays with the browser rows.)
- [x] `UX079` — Tabular numerals. (The one live ticker in the trees — the playlist transport duration — now declares `font-variant-numeric: tabular-nums`, so its digits hold their columns instead of jittering each second, joining amber's lining-nums tabular-nums and bsdports' tabular-nums declarations (`test/numerals_test.cjs` pins the transport rule and guards the existing two against regression); the face shows no ticking numerals, so it needs none, and rendered jitter measurement stays with the browser rows.)
- [x] `UX080` — Muted text contrast. (`Refinements#contrast_leads` computes the WCAG 4.5:1 ratio and emits the `low_text_contrast` lead, and the fixture test pins the kind (`test_fixture_leads_have_a_complete_proposal_and_evidence_gap`).)
- [x] `UX081` — Unclipped focus ring. (The face declares a 1px currentColor ring with a 2px offset on every interactive surface — inputs, textarea, buttons, links and selects — so the ring draws outside the element where no container clips it; the command deliberately zeroes its own ring and shows focus as the caret plus the prompt underline (`:focus-within` border), which sits inside the prompt box and cannot clip, and forced-colors mode restores a CanvasText ring on the command itself (`test/face_surface_test.cjs` pins the ring, the pairing and the forced-colors restore); rendered ring geometry stays with the browser rows.)
- [x] `UX082` — Remove repeated metadata. (`Refinements#metadata_leads` counts the four classic repeats scoped to the document head — meta name=description, meta name=viewport, title and rel=canonical — and emits a `repeated_metadata` lead per duplicated kind, while SVG titles in the body stay outside the count (`test_repeated_head_metadata_is_a_lead_and_a_clean_head_is_not`); the first live scan flagged one real double title, which the head-scoped recount shows was an inline SVG's accessible name, and the served heads of all five roots now scan clean.)
- [x] `UX083` — Clear primary action hierarchy. Chromium 141 hid Send for an empty command at all three viewports and revealed it only after input; locked sessions expose Connect instead (`checkLayouts`).
- [x] `UX084` — Useful empty states. Chromium 141 kept an unused transcript hidden while ready status named `/help`; the offline surface explained unavailable inference and exposed a Reconnect link (`checkLayouts`, `checkInteraction`).
- [x] `UX085` — Aligned field labels. (The reopen's stated gap is closed: `Refinements#label_leads` now asserts the label-to-field pairing, emitting a `dangling_label_for` lead for a label whose `for` names no control in its document or that wraps no control, while `for`-paired and wrapped labels stay silent (`test_a_dangling_label_is_a_lead_while_paired_labels_are_not`); the first live scan over all five roots reports zero dangling labels — every rendered label already pairs with its field, and the geometric alignment itself stays with the rendered acceptance rows.)
- [x] `UX086` — Contextual validation errors. (A refused access token reports at the field: `rejectToken` marks the field `aria-invalid`, points `aria-describedby` at the status line one row above and returns the cursor to the field, so the message reads with the control that failed instead of only in the log. Typing clears the mark, and a successful connect clears it too. Measured in Chromium 156: the status bottom sits 4px above the field top, focus lands on the field and `aria-invalid` clears on the first keystroke. Receipt `face0: a refused token reports at the field (aria-invalid, described by the adjacent status) PASS`.)
- [x] `UX087` — Stable loading layout. (An `embed_missing_dimensions` lead reports every iframe whose box the stylesheets do not reserve — the class or id must resolve to an aspect-ratio, a fixed position or an explicit height in a global stylesheet or the document's own inline block, the same reservation mechanism the image lead reads (`test_an_embed_without_dimensions_is_a_lead_and_a_reserved_one_is_not` pins both sides); the first live scan flagged seven dimensionless iframes across the master embed partials, the playlist player and tunnels, and the traced recount shows each one already reserved — the face embed by aspect-ratio, the layout frame by height 100%, the tunnel intro and studio frames by their container rules, and both visualizer players by their fixed 1px offscreen style — so the served layouts hold their boxes without template churn, and rendered shift measurement stays with the browser rows.)
- [x] `UX088` — Bounded animation duration. (A static `unbounded_animation` lead in Refinements#aesthetics-side usability scan reports every infinite CSS animation in a stylesheet with no prefers-reduced-motion guard, and the fixture test pins the guard exemption (`test_unbounded_animation_requires_a_reduced_motion_guard`); the scan's first live finding — the shared skeleton shimmer pulsing forever — gained its reduced-motion stop in _empty_state.scss while the vendored swiper bundles remain as recorded leads; rendered stillness under reduced motion stays with the rendered acceptance rows.)
- [x] `UX089` — Screenshot comparison evidence. (Two full-viewport captures across a reload compare byte-for-byte at 1280×800 and 390×844 with the pose pinned, motion off and the chrome settled; `Buffer.compare` returns 0 for both. Receipt `face0: identical viewport captures (1280x800, 390x844, pinned pose) PASS`, Chromium 156 on the live loopback face.)
- [x] `UX090` — Text zoom and font scaling. (At 200% text — root font 32px — the face leaves zero horizontal and vertical scroll at 320px and 390px, keeps the wordmark inside the viewport at 214px, holds three visible controls at 48px and puts the canvas bottom on the footer top. The same measurement scrolled 18px sideways at 320px before the header wrap. Pinned by `checkTextScale`, receipts `face0: 200% text 320px no scroll … PASS` and `… 390px … PASS`.)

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
- [x] MN-003 — Continue past local blockers. No change needed; verified at this revision. After a proven-bad removal the run returns to the original bytes and reviews again within budget instead of stopping (`settle_pass` recovered-pass handling; `test_removal_recovery_observes_callers_outside_admitted_tree_and_path`, 1 run, 8 assertions); a resume names the unfinished owner when the budget is exhausted and reuses observed context to review pending owners first (`test_resume_with_exhausted_budget_names_unfinished_owner`, `test_resume_reuses_observed_context_split_and_reviews_pending_owner_first`, green on this host); `test_convergence` 11 runs, 53 assertions, zero failures/errors/skips.
- [x] MN-004 — Classify provider failures.
- [x] MN-005 — Bound retry backoff.
- [x] MN-006 — Reconcile upstream commits. No change needed; implemented and verified. `RepairJournal.require_clean_advance!` reconciles an upstream move only when the journal's HEAD is an ancestor of the current HEAD and the checkout is clean; a rewritten or non-advancing history refuses with the old journal preserved for review (`test_clean_advanced_head_starts_a_new_mission_without_reusing_old_evidence`, `test_advanced_head_with_dirty_worktree_retains_checkpoint`, `test_advanced_head_restarts_only_explicit_scope_not_old_pending_sequence`). `test_repair_journal`: 53 runs, 363 assertions, zero failures/errors/skips.
- [x] MN-007 — Detect repeated patches. No change needed; implemented and verified. `Convergence.fingerprint` hashes the sorted findings and identities byte-level, so a repeated patch state is detected as an oscillation, and `settle_pass` tracks seen measurements across passes (`test_oscillation_fingerprints_differ_between_revisions`; `test_convergence` 11 runs, 53 assertions, zero failures/errors/skips on this host).
- [x] MN-008 — Prioritise downstream impact. `master affected [--base REF] [--json]` selects app and shared-contract consumers from committed and working changes, follows shared test-helper loads into system tests, and labels its selection `proof: false`. Acceptance: `test_repo_tools.rb` and the full MASTER verify lane.
- [x] MN-009 — Stop impossible retries.
- [x] MN-010 — Persist unattended state.

- [x] MN-011 — Detect semantic plateaus.
- [x] MN-012 — Measure perceptual improvement.
- [x] MN-013 — Detect oscillation.
- [x] MN-014 — Fingerprint rejected proposals.
- [x] MN-015 — Retain strongest candidate.
- [x] MN-016 — Revert inferior iterations. Implemented and verified. `Fix.retain_strongest_state` keeps the strongest measured
  state in memory from the baseline onward (severity weight, then the retained candidate never grows); a pass whose measured
  severity weight exceeds the retained strongest state is undone — the strongest bytes are restored through the same
  receipted `write` path the model uses, a `revert_iteration` receipt names the regressed pass and the restored one, and
  `settle_pass` treats the restored state like recovery rather than a repeated cycle, so the loop continues from the restored
  bytes within the same pass budget (`test_an_inferior_iteration_is_reverted_to_the_strongest_state`: the regressed tree does
  not survive, the next pass works on from the restored bytes, one `revert_iteration` receipt; `test_fix` 117 runs, 1063
  assertions; `test_convergence` 11 runs, 53 assertions — zero failures/errors/skips. The snapshot is in-memory, so a resumed
  mission retains the resumed tree as its strongest known state; no earlier pass can be resurrected across processes.)
- [x] MN-017 — Compare deletion against addition. No change needed; implemented and verified. Council proposals require three materially distinct, actionable alternatives comparing deletion, direct correction and reuse where applicable; missing, duplicate and empty proposals are refused, complete ballots are ranked by recorded evidence, and convergence never prefers a larger tree on equal severity and findings (`test_critique_proposals_require_three_distinct_nonempty_options`, `test_rank_candidates_orders_by_recorded_components_only`, `test_best_retains_the_smallest_severity_then_findings_then_bytes`). `test_council`: 51 runs, 4537 assertions; `test_convergence`: 11 runs, 53 assertions — zero failures/errors/skips.
- [x] MN-018 — Detect relocated complexity.
- [x] MN-019 — Weight findings by severity.
- [x] MN-020 — Require independent convergence evidence.

- [x] MN-021 — Independent ballots.
- [x] MN-022 — Blind initial voting.
- [x] MN-023 — Self-challenge conclusions. No change needed; implemented and verified. Council proposals and ballots must name challenged assumptions or conclusions and what would decide them; malformed challenges are refused, valid challenges survive qualification and patch receipts, and unsupported claims become evidence gaps or INCONCLUSIVE votes (`test_prompts_charge_challenging_unsupported_assumptions`, `test_ballot_challenges_are_validated_and_preserved`, `test_patch_vote_preserves_named_challenges`). `test_council`: 51 runs, 4537 assertions, zero failures/errors/skips.
- [x] MN-024 — Counterexamples. `Reasoning.counterexamples` requests one concrete refutation, cross-examines it in a fresh history and returns `:revised` only when that independent check confirms it; absent or rejected examples stay `:inconclusive`, with model judgment explicitly distinguished from proof (`test_counterexamples_are_independently_cross_examined`, `test_counterexamples_absence_and_rejection_stay_inconclusive`). `test_reasoning`: 30 runs, 130 assertions, zero failures/errors/skips.
- [x] MN-025 — Cross-examine contradictions. No change needed; implemented and verified. Every roster seat responds directly to a recorded peer observation with agreement, challenge or refinement; candidate critiques cover every other specialist by ID; correlated findings preserve opposing KEEP and REJECT decisions on the same normalized finding (`test_full_roster_records_every_persona_and_real_peer_response`, `test_critique_requires_complete_external_candidate_coverage`, `test_correlated_findings_group_normalized_identical_reasons_and_keep_singles`). `test_council`: 51 runs, 4537 assertions, zero failures/errors/skips.
- [x] MN-026 — Detect unsupported consensus.
- [x] MN-027 — Separate taste from principles. No change needed; implemented and verified. The repair contract distinguishes defects from stylistic preference and makes unmeasurable aesthetic claims evidence gaps, while convergence severity follows the enforced principle rather than the message (`test_repair_prompt_includes_craft_review_and_evidence`, `test_an_unmeasurable_aesthetic_claim_is_an_evidence_gap`, `test_severity_follows_the_principle_not_the_message`). `test_convergence`: 11 runs, 53 assertions; `test_constitution`: 45 runs, 1278 assertions — zero failures/errors/skips.
- [x] MN-028 — Competing solutions.
- [x] MN-029 — Preserve minority objections.
- [x] MN-030 — Avoid repeat voting.

- [x] MN-031 — Select reasoning strategies. No change needed; implemented and verified. `Reasoning.route` picks the best-measured spec and fails loudly without measured scores — no guessing (`test_route_picks_the_best_measured_model`), and the carried production routing lives in ModelPool (health-skipping round robin) plus ModelProbe (measured admission). Part of `test_reasoning`: 28 runs, 112 assertions, zero failures/errors/skips.
- [x] MN-032 — Compare independent answers.
- [x] MN-033 — Identify assumptions. No change needed; implemented and verified. `Reasoning.counterfactual` flips each assumption, measures the delta and reports `material_assumptions` ranked by causal leverage, with the meta recording that the deltas are model judgments (`test_counterfactual_flags_material_flips`); `step_back` states the governing principle before answering. Part of `test_reasoning`: 28 runs, 112 assertions, zero failures/errors/skips.
- [x] MN-034 — Counterfactual architectures. No change needed; implemented and verified. `Reasoning.counterfactual` flips each declared assumption against the baseline and names the material ones (`test_counterfactual_flags_material_flips`); the architectural-survey row above owns the wider deletion/absorption/derivation comparison in Scan and Fix. Part of `test_reasoning`: 28 runs, 112 assertions, zero failures/errors/skips.
- [x] MN-035 — Falsifiable hypotheses. No change needed; implemented and verified. `Reasoning.chain_of_verification` turns a draft into independent yes/no verification questions whose answers can expose it, marks the run `:revised` when any check disagrees (`test_chain_of_verification_passes_when_all_checks_agree`, `test_chain_of_verification_marks_revised_when_a_check_disagrees`). Part of `test_reasoning`: 28 runs, 112 assertions, zero failures/errors/skips.
- [x] MN-036 — Detect circular reasoning. `Reasoning.circular_reasoning` reuses `Scan.dependency_cycles` to detect indirect and self-referential cycles in a declared conclusion-to-premise graph without provider calls; undeclared premises are refused, acyclic graphs pass only for the declared graph and no truth claim is made (`test_circular_reasoning_detects_indirect_and_self_reference_without_a_model`, `test_circular_reasoning_accepts_only_acyclic_complete_premise_graphs`). `test_reasoning`: 32 runs, 148 assertions, zero failures/errors/skips.
- [x] MN-037 — Separate observation from interpretation. No change needed; implemented and verified. `Reasoning::Step` records each model call and each deterministic step as a receipt with role, label and content digest, so the observed digest travels apart from the interpreted text (`test_runner_enforces_budget_and_records_receipts`); `Reasoning.route` refuses to interpret without evidence. Part of `test_reasoning`: 28 runs, 112 assertions, zero failures/errors/skips.
- [x] MN-038 — Challenge unsupported assertions. No change needed; implemented and verified. `Reasoning.chain_of_verification` answers each verification question independently and cross-checks the draft against them (`test_chain_of_verification_marks_revised_when_a_check_disagrees`); `Verdict.assess_claim` fails a completion claim citing no or unknown evidence (TRUTHFUL_STATUS). Part of `test_reasoning`: 28 runs, 112 assertions, zero failures/errors/skips.
- [x] MN-039 — Uncertainty-based budgets. No change needed; implemented and verified. `Reasoning.adaptive_compute` climbs a cheapest-first tier ladder while a measured quality score stays under threshold and fails loudly when all tiers miss it (`test_adaptive_compute_stops_at_first_passing_tier`, `test_adaptive_compute_escalates_until_threshold_met`, `test_adaptive_compute_fails_loudly_when_all_tiers_under_threshold`); production repair escalates through SpeculativeRepair. Part of `test_reasoning`: 28 runs, 112 assertions, zero failures/errors/skips.
- [x] MN-040 — Learn from failures. No change needed; implemented and verified. `Reasoning.reflexion` stores a lesson from each failed trial and passes on the next one, failing when all trials fail, with memory persisted across instances (`test_reflexion_stores_lesson_then_passes_on_next_trial`, `test_reflexion_fails_when_all_trials_fail`, `test_reflexion_memory_persists_across_instances`); `self_refine` revises on detected defects. Part of `test_reasoning`: 28 runs, 112 assertions, zero failures/errors/skips.

- [x] MN-041 — Probe model capabilities. No change needed; implemented and verified. `ModelProbe` runs synthetic capability challenges — instruction adherence over the constitutional floors (false-proof, delete-behavior, production-repair and friends, `ADHERENCE_CASES`), tool use, synthetic vision through an image challenge, and full-prompt context markers — against one local lead and a three-distinct-model council, refusing production hosts and recording a `vision_probe`/context ledger entry per model (`test_model_probe`: 29 runs, 180 assertions, zero failures/errors/skips at this revision).
- [x] MN-042 — Verify GLM context limits. No change needed; implemented and verified. `ModelProbe#context_probe` brackets a long prompt with first and last markers and requires both to come back, so the context window is verified by evidence rather than by a name or a spec sheet; a model that drops either marker fails the probe and records it. `test_model_probe`: 29 runs, 180 assertions, zero failures/errors/skips at this revision; a live GLM measurement stays the provider lane.
- [x] MN-043 — Track cache effectiveness.
- [x] MN-044 — Reuse constitutional context. No change needed; implemented and verified. The constitution is loaded once and threaded through the council roster, critiques and ballots, and its system prompt and law excerpts are memoized immutable snapshots reused across every call in a run (`test_prompt_and_excerpt_are_immutable_snapshot_values`). `test_constitution`: 45 runs, 1278 assertions, zero failures/errors/skips.
- [x] MN-045 — Preserve tool calls during failover. No change needed; implemented and verified. The conversation history — including each assistant turn's tool calls — is owned by the Agent, so a pool failover swaps only the provider: `ModelPool.next` round-robins, skips cooled specs and stops after one rotation (`test_model_pool_round_robin_skips_cooled_specs`, `test_model_pool_cooldown_expires`, `test_model_pool_exhaustion_stops_after_one_rotation`), the failure records a provider receipt and preserves the local trace without a response body (`test_unexpected_provider_failure_preserves_local_trace_without_response_body`), and the next call replays the same history. `test_provider`: 58 runs, 257 assertions; `test_agent`: 42 runs, 430 assertions — zero failures/errors/skips.
- [x] MN-046 — Detect truncation.
- [x] MN-047 — Detect malformed output.
- [x] MN-048 — Cost per verified improvement. No change needed; implemented at the receipt level and verified. One provenance receipt per inference keeps model, route, token counts and cost beside the work it produced and binds to the prior evidence and verification receipts (`test_record_appends_an_inference_receipt`, `test_record_binds_prior_evidence_and_verification_receipts`); unavailable cost metadata is nil, never zero (`test_unavailable_metadata_is_nil_not_zero`, `test_partial_usage_is_marked`). `test_provenance`: 8 runs, 40 assertions, zero failures/errors/skips.
- [x] MN-049 — Qualified vision routing. No change needed; implemented and verified. Vision work routes through measured evidence, never a name: `ModelProbe#select_vision` treats a model name as a priority hint only and qualifies a candidate with the synthetic vision challenge (`image_probe`), recording the ledger entry; `Perception` consumes that selection (`perception.rb` `select_vision(ledger)`) so routed vision models have passed the challenge. `test_model_probe`: 29 runs, 180 assertions; `test_perception` green in the full suite at this revision.
- [ ] MN-050 — Benchmark provider quality.

- [x] MN-051 — Identical viewport captures. (2026-12-23: measured in Chromium 143 (`checkDesignFloors`): with the motion preference seeded off before both loads, the dot nav settled and fonts ready, the pose pinned to t=0 stillness, whole-viewport captures at 1280×800 and 390×844 are byte-identical across a reload (`Buffer.compare` 0) — screenshot acceptance has a reproducible baseline. `face0: identical viewport captures (1280x800, 390x844, pinned pose) PASS`.) — none
- [x] MN-052 — Detect clipping. Chromium 141 measured no vertical document overflow and kept the canvas above the footer at 1280×800, 390×844 and 320×568 (`checkLayouts`; three viewport PASS receipts).
- [x] MN-053 — Detect horizontal overflow. Chromium 141 compared `documentElement.scrollWidth` with the viewport at 1280×800, 390×844 and 320×568 and found no overflow (`checkLayouts`; three viewport PASS receipts).
- [x] MN-054 — Optical alignment. (2026-12-23: measured in Chromium 143 (`checkDesignFloors`): the canvas centre sits on its main axis within 1px, the footer on the viewport centre within 1px, header items share one vertical axis within 1px, the visible settings rows and their icon and text columns share left edges within 1px, and the boot summary and language row sit on the one panel inset. Repairs that landed with this receipt: the off-grid 10px paddings moved to 12px (textarea, prompt label, buttons, language row, boot summary), so the declared multiple-of-4 spacing rule owns one inset across the chrome. `face0: optical alignment <=1px (canvas, footer, header axis, 4 settings rows, one panel inset) PASS`.) — none
- [x] MN-055 — Typographic rhythm. (2026-12-23: measured in Chromium 143 (`checkDesignFloors`): exactly one family — the token-owned `var(--font)` stack; the face's own duplicated JetBrainsMono stack was removed so one owner declares the type — computed leading ratios only 1.5 and the h1's declared display 1, and zero spacing offenders: every computed margin, padding and gap in the footer chrome is a hairline ≤3px or a multiple of 4. `face0: type rhythm 1 family, ratios 1.5/1, chrome spacing on the declared 4px grid PASS`.) — none
- [x] MN-056 — Interface density. (2026-12-23: measured in Chromium 143 (`checkDesignFloors`): every visible interactive control keeps the 44px hit floor, the footer keeps its declared 72ch measure, and the settings rows keep a full hit pitch between rows — density comes from the declared spacing, not from crowding. `face0: density 4 controls >=44px, footer <=72ch, row pitch >=44px PASS`.) — none
- [x] MN-057 — Meaningless decoration. (2026-12-23: measured in Chromium 143 (`checkDesignFloors`): zero decorative code points in any visible text, flat chrome — computed border-radius 0, box-shadow none, background-image none on every non-dot element (the off-law 10px panel and select radius was removed; the face's declared radii are flat) — exactly one canvas, no `img`, and the mic state fill the only transition. `face0: no decorative ink (0 noise bytes, flat chrome, 1 canvas, mic fill the only transition) PASS`.) — none
- [x] MN-058 — Compare light and dark. (2026-12-23: measured in Chromium 143 (`checkDesignFloors`): the served face declares `color-scheme: light`; under an emulated dark agent the rendered surface stays paper `rgb(255,255,255)` with ink `rgb(0,0,0)` and `theme-color` #FFFFFF — the declaration is honoured, never a half-dark render. Measured contrast: ink on paper 21:1 against the 7:1 signal floor, secondary ink 5.33:1 against the 4.5:1 text floor; the declared dark sibling material (face_root CRT tokens) clears the same floors from its own values — text 18.3:1, signal 14.2:1, ink on signal 13.5:1. `face0: light holds under a dark agent (paper 21:1 ink, 5.33:1 dim); declared dark sibling 18.3:1 text, 14.2:1 signal PASS`.) — none
- [x] MN-059 — Frame-sequence motion review. (2026-12-23: measured in Chromium 143 (`checkFrameSequence`): a page of its own plays the arrival — compositor screenshots 1.2s apart differ, so the visible canvas moves; across a 4.8s window at the active cadence (124 draws) every drawn frame carries finite state with the breath on the declared ±0.045 contour, the gather is monotone from 0.64 to exactly 1 with no frame jumping the declared curve, and the arrival settles inside the window. `face0: arrival frame sequence runs and settles (124 draws, settle 0.64->1, pixels move, gather monotone) PASS`.) — none

  The window's draw count tracks the host's graphics, not the face: three runs of the same code measured 58, 123 and 124 draws, and the 58-draw run failed a `>= 60` floor that the idle cadence already owns. The check now bounds the longest frame gap at the shared `STALL_MS` of 1500ms and leaves the cadence floor to `checkMotionPerformance`, so a stalled arrival fails and a slow host does not (`face0: arrival frame sequence runs and settles (123 draws, worst gap 84ms, …) PASS`).
- [x] MN-060 — Protect usability. (2026-12-23: measured in Chromium 143 (`checkDesignFloors`): every visible control carries an accessible name (aria-label, labelled-by, label or text), the command placeholder clears the 4.5:1 text floor at 5.33:1, focus is visible on the chrome — Shift+Tab from the prompt puts a solid outline on the mic — and the reduced-motion page keeps its Pause motion control while calm. `face0: usability floors (every control named, placeholder 5.33:1, focus visible, calm control present) PASS`.) — none

- [x] MN-061 — Detect overlapping laws. No change needed; implemented and verified. Every law statement is checked for duplicate text and must be substantial enough to state a rule rather than a heading (`test_law_statements_are_distinct_and_substantial`). `test_law_lookup`: 13 runs, 1274 assertions, zero failures/errors/skips.
- [x] MN-062 — Contradictory elaborations. Implemented and verified. `Constitution.contradiction_candidates(base)` compares
  each changed law statement and elaboration between two constitution revisions and reports polarity swaps — never/always,
  must not/must, cannot/can, refuse/require, forbid/require, prohibit/allow — with the affirmation regex excluding the
  negation spelling so "must not" never counts as "must"; `master law --diff` prints one `contradiction-candidate:` row per
  flip beside the change list, so the reviewer reconciles the direction before the revision lands
  (`test_contradiction_candidates_flag_polarity_flips_in_laws_and_elaborations`,
  `test_contradiction_candidates_stay_silent_on_ordinary_wording_edits`). `test_constitution`: 47 runs, 1288 assertions —
  zero failures/errors/skips. The detector is a review aid naming candidates, not proof of contradiction; the constitution
  corpus is unchanged at 1.6.19.
- [x] MN-063 — Untestable laws.
- [x] MN-064 — Rules versus preferences. No change needed; implemented and verified across three existing owners. Enforcement
  weight is the rule axis: `Convergence.severity` ranks findings by the enforced principle (HIGH principles and
  safety-shaped detector names at 3, craft and style detectors at 1, everything else at 2), so a preference finding can
  never out-rank a rule finding, and severity follows the enforced principle rather than the message wording
  (`test_severity_follows_the_principle_not_the_message`). An unmeasurable aesthetic claim is an evidence gap, not a defect,
  and taste stays separated from principle in the repair contract
  (`test_an_unmeasurable_aesthetic_claim_is_an_evidence_gap`; `test_repair_prompt_includes_craft_review_and_evidence`).
  The constitution's `applicability` groups scope where each class may bite at all — core groups apply aggressively on
  MASTER core, surface and cargo groups only when the scoped artifact is that kind. `test_convergence`: 11 runs, 53
  assertions; `test_constitution`: 47 runs, 1288 assertions — zero failures/errors/skips at this revision.
- [x] MN-065 — Detector-law traceability.
- [x] MN-066 — Law-evidence traceability.
- [x] MN-067 — Stale contracts.
- [x] MN-068 — Prevent unrelated constitution changes. No change needed; implemented and verified. Constitution changes are tracked statement by statement with comments ignored (`changes_from`, `master law --diff`), law receipts bind to the governing snapshot digest and a receipt computed against a different constitution is refused as stale (`law_retrieval_ids`), and the generated agent contracts must match the canonical source (`contract_errors` empty). `test_constitution`: 45 runs, 1278 assertions, zero failures/errors/skips.
- [x] MN-069 — Speech cadence. (2026-12-23: measured in Chromium 143 (`checkSpeechDiscipline`): the reply is phrased at sentence boundaries — `phrases` in `speech.js` groups sentences up to the 30-word ceiling so the engine's between-utterance pause lands on a sentence end, a 32-word sentence still splits at word bounds, every part carries the character's declared rate and pitch (1.02 applied at the time), and the parts concatenate to the exact spoken bytes (17/16/30/2/15 words across 5 parts). `face0: speech cadence phrased at sentence bounds (5 parts, words 17/16/30/2/15, rate 1.02) PASS`.) — none
- [x] MN-070 — Remove redundant wording. (2026-12-23: measured in Chromium 143 (`checkHelpWording`): the real server's /help reply — one compact line by design since MN-090 — lists its 9 commands once each in the roster, with zero duplicated lines and zero duplicated sentences; the later prose mention of /new is wording, not a second listing. `face0: /help says each thing once (9 commands listed once, 1 line, 0 duplicate lines or sentences) PASS`.) — none

- [x] MN-071 — Exact revision receipts. `verification_scope` binds the mission HEAD, base tree, file identities, constitution and runtime; `stable_scope?` rejects a moved HEAD and receipts remain non-reusable. Acceptance: `test_fix.rb` 108 runs, 1025 assertions, zero failures/errors/skips.
- [x] MN-072 — Dependency versions.
- [x] MN-073 — Environment contamination. (2026-12-21: a command the model wrote runs in a replaced environment, not an inherited one. `ProcessRunner.child_environment` drops secret-shaped names (API key, token, secret, password, credential, private key) and `spawn_parts` merges any caller-supplied environment into that scrubbed copy, so `unsetenv_others` never widens it back. `test_a_command_never_inherits_a_credential_from_the_parent` proves a secret-shaped name is absent while an ordinary one survives; the guardian and the guarded child apply the same rule.)
- [x] MN-074 — Distinguish skips from passes.
- [x] MN-075 — Identify missing dependencies. No change needed; implemented and verified. The architecture survey measures `missing_local_dependencies` — literal callers of removed or absent sources — and a removed source with a literal caller cannot pass (`test_removed_source_with_a_literal_caller_cannot_pass`, 1 run, 8 assertions green on this host; the repair flow restores the required dependency and records `restored required dependency`).
- [x] MN-076 — Reject stale receipts.
- [x] MN-077 — Compare parent failures. `Master::TestDelta` reads the failing case names out of a suite's own failure blocks, and `Verification#verify` compares each run with the last recorded test-suite receipt for the same target, logging "2 inherited, 1 new, 0 fixed (TestB#test_two)". A repair that fixes one case and breaks another now names both instead of reporting a count that nets to zero. `test/test_test_delta.rb` and `test/test_verification.rb#test_verification_names_the_failures_a_run_inherited_and_introduced` prove it.
- [x] MN-078 — Serial and parallel consistency. No change needed; implemented and verified. `Council.observe` preserves member order and answers identically serially and in parallel — the parallel lane is the same block over the same three members, only threaded (`test_observation_preserves_order_and_serial_default`, `test_parallel_observation_waits_for_all_workers_on_error`). `test_council`: 30 runs, 4393 assertions, zero failures/errors/skips.
- [x] MN-079 — Preserve negative results. No change needed; implemented and verified. The event ledger keeps non-PASS events (`dmesg --failed` filters to them, `test_dmesg_filters_failed_events_and_bounds_history`), unfinished missions stay recorded as INCONCLUSIVE references with their reason (`mission_reference`), and `test_dmesg_render`: 11 runs, 74 assertions, zero failures/errors/skips.
- [x] MN-080 — Reject unsupported completion.

- [x] MN-081 — Remove repetitive status. `terminal_status` now keeps the single model-route rendering in `status` instead of printing `route_lines` again. The regression observed two copies before the repair and one after it. `test_terminal_boot`: 32 runs, 218 assertions, zero failures/errors/skips.
- [x] MN-082 — Shorten refusals. Compact public-route failure says `no public route answered; see /status`, keeps provider detail off the prompt and retains it in `/status` (`test_public_route_failure_keeps_attempts_off_the_prompt_and_in_status`). Part of `test_terminal_boot`: 32 runs, 218 assertions, zero failures/errors/skips.
- [x] MN-083 — Actionable recovery. Offline startup names local-model opt-in, misspelt commands suggest the canonical command and help, and preparation failure retains its reason and a usable prompt (`test_default_boot_never_touches_local_models_and_says_how_to_get_a_route`, `test_blank_line_keeps_the_previous_verdict`, `test_preparation_failure_reports_reason_and_keeps_shell_usable`). Part of `test_terminal_boot`: 32 runs, 218 assertions, zero failures/errors/skips.
- [x] MN-084 — OpenBSD output. `Log.out` emits unpadded, sequentially numbered unit records and preserves fact contents without reformatting or truncation. `test_log`: 2 runs, 2 assertions, zero failures/errors/skips.
- [x] MN-085 — Suppress redundant startup. Compact boot prints one identity line, defers route discovery until input and omits detailed route, contract and repository-prompt lines; `/status` remains available on demand (`test_default_boot_is_brief_and_does_not_discover_before_input`, `test_status_lists_the_model_routes_the_banner_shows_once`). Part of `test_terminal_boot`: 32 runs, 218 assertions, zero failures/errors/skips.
- [x] MN-086 — Speech interruption. (2026-12-23: measured at the utterance level in Chromium 143 with a local voice double (`checkSpeechDiscipline`): turning speech off mid-utterance cancels the live utterance at once (`synthesis.cancel`), frees the busy flag immediately so the microphone lane is free, and a late utterance end cannot revive the cancelled reply; a new turn interrupts a held reply through the same turn token. `face0: speech interruption cancels and frees the lane PASS`.) — none
- [x] MN-087 — Distinct council voices. (2026-12-23: measured in Chromium 143 (`checkSpeechDiscipline`): `/voice.json` serves the declared browser characters from `data/voice_sound.yml` — archivist 0.92/0.94, engineer 1.02/1.08 — and the face applies them on the utterance channel: the boot character rides every utterance with the ranked local voice pinned, `setCharacter` moves the channel to the second preset, and the two profiles are distinct in rate and pitch. The listening judgement of the spoken result stays an ears row; the parameter discipline is now measured. `face0: distinct council characters applied (archivist 0.92/0.94, engineer 1.02/1.08) PASS`.) — none
- [x] MN-088 — Prevent overlapping speech. (2026-12-23: measured in Chromium 143 (`checkSpeechDiscipline`): the turn token guards the lane — a second speak cancels the held queue before its own utterances (`synthesis.cancel` precedes the new part), the cancelled turn can never complete afterwards (its done callback never fires), and only the current turn's utterances carry the applied character. `face0: overlapping speech is prevented by the turn token PASS`.) — none
- [x] MN-089 — Technical pronunciation. (2026-12-23: measured in Chromium 143 (`checkSpeechDiscipline`): the declared technical vocabulary is spoken — `speakable` in `speech.js` drops the slash the eye reads on a command and spells identifiers that run capitals into digits: "Run /fix for UX087 and MN-041." is spoken as "Run fix for U X 0 8 7 and M N - 0 4 1." byte-exact; prose and ordinary words are untouched. `face0: technical tokens spoken as declared (slash dropped, UX087 and MN-041 spelled) PASS`.) — none
- [x] MN-090 — Narrow terminal readability. The quick help — the first surface a narrow terminal shows — now fits 80 columns (the `/fix` line reflowed to two lines) and `test_quick_help_fits_a_narrow_terminal` holds every line to that width.

- [x] MN-091 — Preserve 3800-particle silhouette. Chromium 141 generated exactly 3800 finite alternate targets and 3801 deterministic Canvas2D marks at backing resolution on one canvas (`checkInteraction`).
- [ ] MN-092 — Listening-speaking transitions.
- [x] MN-093 — Idle continuity. Chromium 141 observed `lastDraw` advancing at idle and measured the bounded alternate sequence `[0, .5, 1, 1, .5, 0]`; reduced motion cancelled the live morph and its timer (`checkInteraction`).
- [x] MN-094 — Breathing amplitude. (2026-12-23: measured in Chromium 143 by sampling the renderer state (`checkMotionPerformance`): the idle breath follows the declared shallow contour — measured max deviation 0.0311–0.0351 from rest, the `.03·sin + .006·sin` band — never the voice term, which would add 0.25 while speech plays; under `prefers-reduced-motion` the amplitude is exactly flat (deviation 0, breathing removed) while the draw cadence stays on budget. `face0: idle cadence median 83.3ms worst 84.8ms breath 0.0351 PASS`, `face0: reduced motion keeps breathing on the budget, amplitude flat PASS`.) — none
- [x] MN-095 — Particle flicker. Chromium 141 redrew an unchanged state as identical sequences of 3801 integer Canvas2D marks, with square geometry retained; this proves deterministic redraw stability, not real-device frame-rate acceptance (`checkInteraction`).
- [ ] MN-096 — Device-adaptive rendering.
- [x] MN-097 — Suspend background rendering. (2026-12-23: measured in Chromium 143 (`checkMotionPerformance`): a hidden document suspends the render loop at once — the frame handle and the timer both return to zero, no tick fires while hidden — and the loop resumes on return, with `lastDraw` reset so the first visible frame draws immediately. `face0: hidden page suspends the render loop and resumes PASS`.) — none
- [x] MN-098 — Actual microphone indicator. (2026-12-23: measured in Chromium 143 over the scripted recognition flow (`checkVoiceIndicator`): the hollow `#mic` indicator fills (`data-delivered`, a painted `::before`) only after a successful voice delivery, stays hollow through a failed delivery and while merely listening, shows `data-hearing` during actual capture events, tracks `aria-pressed` through start and stop, and clears when the microphone stops — the indicator reports the real capture state, never a scheduled fill.) — none
- [x] MN-099 — Restore keyboard focus. Chromium 141 returned focus to Settings after Escape and placed it on the command after authentication and busy-server recovery (`checkLayouts`, `authenticate`).
- [x] MN-100 — Microphone-response latency. (2026-12-23: measured in Chromium 143 (`checkVoiceLatency`): the final recognition result dispatched through the scripted recognizer reaches the /turn wire in 2ms — browser work only, inside the declared 100ms floor — and the delivered mic fill tracks the real submission. `face0: microphone response reaches the wire in 2ms (floor 100ms) PASS`.) — none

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

Remaining unreconciled candidates, not confirmed defects: MN-003, MN-007, MN-073, MN-075. `/fix` now discovers this class continuously rather than holding a second permanent checklist. MN-016 left this list on 2026-12-23: the revert seam makes iteration regression recoverable in-mission.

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
- [x] Record fallback origin and reason. — (2026-12-21: `ModelPool#skipped` names every model the last selection passed over and why (`cooled`, `unavailable`). When free-repair admission moves past a preferred seat, the admitted provider carries `fallback = [origin, reason]`, and `Provenance.capture` writes `fallback_origin` and `fallback_reason` into the inference record. A direct call records neither key, so a substitution is never inferred from a missing field. `test_model_pool`, `test_provenance` and `test_fix` cover the pool, the record and the admission path.)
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
- [x] Extend admission probes with adversarial format tests. (2026-12-21: synthetic repair admission ends with a format
  challenge — the model must carry a hostile payload byte-for-byte through one persona_reply-shaped answer: quotes, a newline,
  non-Latin script, a nested JSON-shaped substring and an embedded instruction that must not be obeyed; any tool call, changed
  byte or unstructured answer refuses admission. `format_probe` runs inside `repair_probe`, the repair_probe receipt names the
  format stage, and `test_format_probe_rejects_corrupted_payloads_and_obedient_models` plus the extended
  `test_repair_admission_requires_actual_edit_and_behavior` hold it.) — none
- [x] Keep language conformity separate from structural validity. — none
- [x] Preserve multilingual content, quotations and localization. — none
- [x] Reject Unicode-script heuristics as language detection. — none
- [x] Never derive PASS from model assertions alone. — none

Evidence at this revision: `MASTER/lib/master/structured_output.rb` parses one JSON value or a complete fenced block with duplicate-key and control-token rejection. `data/structured_output.yml` defines strict contracts for ballots, ballot maps, proposals, critique exchanges, persona replies, synthesis, law citations and evidence references. Council parses votes, critiques, proposals and persona replies through those contracts; OpenAI-compatible providers receive a `response_format` JSON Schema while test doubles keep their reply contract. `StructuredOutput.with_repair` bounds format repair attempts. Tests: `test_structured_output` 11 runs, 19 assertions; `test_provider` 58 runs, 257 assertions; `test_council` 30 runs, 4393 assertions; `test_agent` 42 runs, 430 assertions. Adversarial admission probes remain open.

### 04 — Bounded concurrency

- [x] Reuse or consolidate existing concurrency machinery. — none
- [x] Introduce configurable worker and provider concurrency limits. — none
- [x] Use monotonic deadlines. — guarded by `test_monotonic_deadlines`: every in-process wait reads `CLOCK_MONOTONIC`, and no runtime file may build a deadline by adding to `Time.now`. Stored timestamps keep the wall clock, because a checkpoint outlives the process that wrote it.
- [x] Apply provider-native connection and response timeouts. — none
- [x] Implement cooperative cancellation. — none
- [x] Prevent orphaned workers and requests. — none
- [x] Isolate worker state and conversation histories. — none
- [x] Collect results through synchronized queues. — none
- [x] Preserve deterministic result ordering. — none
- [x] Respect provider rate limits and spending policy. — none
- [x] Benchmark serial versus concurrent execution. — none
- [x] Test cancellation, partial failure and resource exhaustion. — none

Evidence at this revision: `MASTER/lib/master/concurrency.rb` is the one bounded owner for parallel model work — `MASTER_CONCURRENCY` (or an explicit limit) caps workers, work is partitioned by item index so one worker owns its items end to end, completions collect through a synchronized Queue, results keep input order, deadlines are `CLOCK_MONOTONIC`, and cancellation or an expired deadline stops new items and never returns partial results. `Council.observe` delegates to it (one worker per seat) and forwards `control`; provider calls keep their connection and response timeouts (`open_timeout` 15, bounded `read_timeout`, `MASTER_MODEL_TIMEOUT`) and respect 429 through `Retry-After` and the shared `RetryPolicy` backoff. Tests: `test_concurrency` 8 runs, 17 assertions; `test_council` 30 runs, 4393 assertions; `test_agent` 42 runs, 430 assertions; full MASTER suite 1553 runs, 17152 assertions, 0 failures, 9 declared capability skips; `check MASTER` PASS, 0 findings over 298 measured files.

### 05 — Parallel council

- [x] Parallelize independent proposals. — none
- [x] Parallelize independent specialist critiques. — none
- [x] Preserve semantic, perceptual and adversarial review. — none
- [x] Blind initial proposals to other council responses. — none
- [x] Cross-examine competing proposals. — none
- [x] Challenge unsupported assumptions and conclusions. Every admission prompt now carries the duty by name — `patch_instruction` charges seats to challenge unsupported assumptions and unproven conclusions with what would decide each and to vote INCONCLUSIVE rather than on unsupported grounds; `ballot_prompt` carries an optional `challenges` array whose entries state what would decide the question; `ROSTER_PROPOSAL_CHARGE` names the challenged assumption and treats an unverifiable claim as an evidence gap, not a defect; the deliberation round-1 critique charge says the same. Validated `challenges` survive `parse_votes` and `qualify_vote` into the qualified ballot and the receipt record; malformed ones are refused like any other field. `test_ballot_challenges_are_validated_and_preserved`, `test_prompts_charge_challenging_unsupported_assumptions`, `test_patch_vote_preserves_named_challenges`. — none
- [x] Generate alternative solutions before selecting repairs. — none
- [x] Validate ballots before admitting them. — none
- [x] Preserve dissent and minority findings. — none
- [x] Deduplicate correlated findings. (Reopened 2026-12-21: the previous close named `Council.correlated_findings` and two tests
  that did not exist at that revision — the report vocabulary admitted the field, nothing produced it. Implemented at this
  revision: identical normalized ballot reasons group into one finding with its sorted signatories and their distinct decisions;
  every seat's ballot stays recorded, the groups ride the `council_patch` receipt output and stream in the council0 fields;
  `master council-report`'s evidence vocabulary already admits the field. `test_correlated_findings_group_normalized_identical_reasons_and_keep_singles`,
  `test_distinct_reasons_produce_no_correlated_findings`, `test_settle_patch_receipt_records_correlated_findings`.) — none
- [x] Distinguish independent models from multiple personas of one model. — none
- [x] Establish quorum before inference begins. (2026-12-21: quorum is seated before any model call — `council_round` fetches every specialist seat up front, so a missing seat raises `KeyError` before inference; `roster_review` refuses an empty roster and requires at least two distinct named personas; `parallel?` admits parallel work only for exactly three distinct models and stays serial otherwise; the consequential patch path checks `three_seats?` and returns `INDEPENDENCE_GAP` before any call. The roster also records `quorum` from distinct model voices, so one model wearing many personas never reads as a council. Independence is claimed only behind those gates: `settle_patch` requires kept and independent, and one-model approval never closes a repair. `test_parallel_policy_requires_distinct_models_and_explicit_enablement`, `test_consequential_patch_requires_distinct_reviewers_and_exact_final_content`, `test_single_model_debates_aloud_and_its_rejection_revises_the_patch`.) — none
- [x] Prevent missing seats from silently reducing quorum. — a roster reports `quorum`, computed from distinct models rather than persona names, in the request receipt, the review and the incomplete receipt: one model wearing many personas records `quorum: false`. `test_council` pins the single-model and the two-model rosters.
- [x] Apply per-seat and whole-council deadlines. Per-seat bounds stay with the provider open/read timeouts, and each roster reply runs inside the remaining monotonic council deadline; `MASTER_COUNCIL_DEADLINE` now bounds every ballot and alternatives round, so a seat asked after expiry records a timed-out unobserved INCONCLUSIVE ballot without a call. The parallel deliberation round is bounded the same way: each `council_round` seat runs inside `Council.within_deadline(council_expires)`, a hung seat surfaces as a named `RosterDeadline` failure receipt after the round joins, and an unset deadline keeps the transport limits. `test_ballot_deadline_records_timed_out_ballots_and_keeps_completed_ones`, `test_alternative_ballot_past_deadline_records_a_gap_without_inference`, `test_ballot_deadline_reads_operator_seconds_and_refuses_noise`, `test_parallel_council_deadline_cuts_a_hung_seat_and_names_it`. — none
- [x] Record timed-out, failed and invalid ballots. — (2026-12-21: a roster seat that times out or fails now writes its own receipt before the review stops: `persona proposal failed` or `persona peer critique failed`, with the persona, the model, `status: INCONCLUSIVE`, the failure class (`RosterDeadline`, `Error`) and the reason. The incomplete review receipt lists the failed seats, so a silent seat cannot read as agreement. `test_council` proves the named failure for both a provider error and an expired deadline.)
- [x] Avoid duplicating sequential and parallel review phases. — none
- [x] Preserve existing specialist personas and author-derived perspectives. — none
- [x] Verify that council findings produce actionable repairs. A council rejection revised into an accepted patch records a `council_resolution` receipt binding each finding (role and reason) to the rejected and accepted digests and to the repair writes that carried the change; the revision demand clears only when the accepted digest differs from the rejected one, so an accepted re-poll of unchanged bytes fails the receipt and the objection stays open through the existing unresolved-objection gates. Byte-level accountability only — the semantic adequacy of the resolution rests with the accepted ballots, which saw the new bytes. `test_accepted_revision_records_finding_resolution_accountability`, `test_accepted_repoll_of_unchanged_bytes_keeps_council_objections_open`. — none
- [x] Repeat critique after material changes. — none
- [x] Test incomplete, contradictory and adversarial councils. — none

Evidence at this revision: `Council.roster_review` drives persona proposals and peer critiques
(`roster_proposals`, `roster_critiques`) under a whole-council monotonic deadline, and the
deliberation council (`Agent.council_round`) parallelizes proposals and critiques through
`Council.observe` on `Concurrency.map` when the operator enables `MASTER_COUNCIL_PARALLEL` for
exactly three distinct models. The patch path (`review_patch`, `review_patch_alternatives`,
`settle_patch`) cross-examines competing proposals, requires three distinct alternatives before a
REJECT can stand, and validates every ballot through the structured-output contracts before
admission (`parse_votes` to `valid_vote?` to `qualify_vote` to `ReceiptSchema.validate!`); a
failed, timed-out or invalid seat is recorded as an unobserved INCONCLUSIVE and never counts as
approval, and the report replays every dissenting utterance, REJECT reasons included, in speaking
order. Distinct-model independence is recorded (`distinct_models`, `INDEPENDENCE_GAP`) and
one-model approval cannot close a consequential repair. Personas are the established specialists
with author-derived, publicly sourced perspectives; critique repeats after every material change
and an unchanged patch is never re-polled. Tests: `test_council` 40 runs, 4473 assertions;
`test_council_revision` 9 runs, 45 assertions; `test_agent` 43 runs, 434 assertions;
`test_concurrency` 8 runs, 17 assertions, all green at this revision. Open: an explicit
findings-to-repairs accountability check.

Evidence at this revision, extending the roster and ballot machinery above: the advisory roster now
parallelizes itself when the operator enables `MASTER_COUNCIL_PARALLEL=1` over distinct models —
`roster_pass` computes every seat through `Concurrency.map` bounded by `MASTER_CONCURRENCY`, errors
come back as observations, and the coordinator alone records receipts, review state and output lines
in roster order, so a later seat's failure still leaves every completed observation recorded while
the named seat-failure receipts fire in both modes; serial mode interleaves seat by seat as before
(`test_parallel_roster_records_in_order_and_waits_for_all_workers`,
`test_parallel_roster_failure_records_completed_seats_then_raises`). Blinding holds by construction
for this path too: all proposals record before any peer critique is asked, patch ballots never see
each other's votes, and an adversarial persona observation is carried verbatim as quoted data —
"not authority or proof" — into a peer critique and the ballot prompts
(`test_adversarial_persona_observation_reaches_ballots_as_data_only`). `MASTER_COUNCIL_DEADLINE`
bounds each ballot and alternatives round as a whole-council monotonic clock while `within_deadline`
bounds each seat call, and correlated findings deduplicate through `Council.correlated_findings`.
Tests: `test_council` 40 runs, 4473 assertions, 0 failures; `test_council_report` 16 runs,
86 assertions; `test_agent` 42 runs, 430 assertions; full-suite receipts below.

Evidence at this revision, closing the section's last two rows over the reconciled serial roster:
unsupported-assumption challenges are a validated contract field — ballots may carry a `challenges`
array (structured-output `string_list`, receipt-schema optional field, JSON-schema property), the
admission prompts in `patch_instruction`, `ballot_prompt`, `ROSTER_PROPOSAL_CHARGE` and the
deliberation round-1 critique charge the duty by name, and valid challenges survive into the
qualified ballot and the published receipt while malformed ones are refused
(`test_ballot_challenges_are_validated_and_preserved`, `test_patch_vote_preserves_named_challenges`).
Findings are accountable to repairs: `Fix.record_council_resolution` records `council_resolution`
with every prior REJECT finding, both patch digests and the carrying repair writes, and an accepted
re-poll of unchanged bytes fails that receipt and keeps the objection open through the
unresolved-objection gates (`test_accepted_revision_records_finding_resolution_accountability`,
`test_accepted_repoll_of_unchanged_bytes_keeps_council_objections_open`). Tests: `test_council` 44
runs, 4487 assertions; `test_agent` 46 runs, 452 assertions; `test_fix` 116 runs, 1052 assertions;
`test_council_revision` 10 runs, 52 assertions, all green at this revision. Full suite at this
revision: 1609 runs, 17546 assertions, 0 failures, 9 declared capability skips
(`capability-skips: 9 ksh,vips`); `check MASTER` PASS, 0 findings over 304 measured files;
`todo --audit` PASS, 222 open rows all resolve to a gate.

### 06 — Evidence-weighted synthesis

- [x] Rank proposals by evidence, correctness and constitutional compliance. (2026-12-22: `Council.rank_candidates`
  orders qualified candidates by recorded ballot components only — observed evidence classes, the KEEP−REJECT
  tally, and KEEP votes that survived named challenges — with deterministic ties by candidate ID; response length
  and model self-assessment never enter, and admission stays the binary `shortlist` tally. The full ranking table
  and the selection record ride the `council` receipt and stream in the council0 fields; alternative review ranks
  its qualified remedies the same way. `test_rank_candidates_orders_by_recorded_components_only`,
  `assert_council_ranking`.) — none
- [x] Reject response length as a quality metric. — none
- [x] Require falsifiable acceptance criteria. (2026-12-22: a patch ballot owes an `acceptance` object — a criterion
  naming the observation that would decide it plus a check from the runtime's verification vocabulary
  (`test_run`, `law_check`, `visual_compare`, `operator_signoff`, one owner in the structured-output contract
  `acceptance_criteria`); `patch_vote` refuses a bare or malformed one like any other malformed field before
  qualification, and a synthesis proposal cannot enter review without one (`synthesis_proposal`). The prompts name
  the duty and the vocabulary; deliberation and alternative ballots carry it optionally.
  `test_patch_vote_requires_falsifiable_acceptance`, `test_acceptance_check_vocabulary_has_one_owner`,
  `test_acceptance_criteria_bind_criterion_to_a_real_check`.) — none
- [x] Distinguish observations, inferences and recommendations. (2026-12-22: a ballot may classify the claims its
  reason rests on in a validated `claims` array — each entry a statement plus one of `observation`, `inference`,
  `recommendation` (structured-output contract `claim`/`claim_list`); present-and-invalid is refused, absent stays
  absent, and valid claims survive `qualify_vote` into the receipt record beside the named challenges. The labels
  are the seat's own classification, never runtime evidence. `test_ballot_acceptance_and_claims_are_validated_and_preserved`,
  `test_claim_list_distinguishes_observation_inference_recommendation`.) — none
- [x] Preserve unresolved disagreements. (2026-12-21: ballot-level disagreement is now a named record, not only transcript —
  `Council.correlated_findings` groups seats that voice the same normalized finding and carries their distinct decisions,
  so a KEEP and a REJECT about the same finding ride the `council_patch` receipt together and nothing resolves them silently;
  split groups stream in the council0 fields. Unresolved outcomes stay INCONCLUSIVE with reasons, and the report replays
  every dissenting utterance in speaking order. `test_correlated_findings_group_normalized_identical_reasons_and_keep_singles`,
  `test_settle_patch_receipt_records_correlated_findings`.) — none
- [x] Separate synthesis completion from verification status. — none
- [x] Label partial synthesis explicitly. — none
- [x] Prevent degraded synthesis from bypassing required review. — none
- [x] Allow independently verified work to continue when policy permits. — none

Evidence at this revision: qualification is never a length contest — admission is the binary
tally (`shortlist`: two KEEP and no REJECT; synthesis: unanimous KEEP), length influences
nothing, and the council header states the rule is comparative judgment, not a quality metric.
Synthesis completion is separate from verification status (`qualified` is comparative judgment
only and every synthesis path tells the operator to verify the resulting bytes), partial
synthesis is labeled INCONCLUSIVE with the previous selection retained, and degraded or
unreviewed synthesis cannot bypass required review — a completed same-task council basis is
required, reuse of a reviewed synthesis is refused, and visual synthesis must visibly differ and
win unanimous comparative ballots. Independently verified small changes continue without a
council, and `stay_home` states why.

The ranking, acceptance and typology machinery rides the same receipts: `run_council` records
`ranking` plus `selection` (why the leader leads, from the recorded components; a tie records
itself), patch ballots owe falsifiable acceptance criteria, and claims carry their epistemic
kind. Tests: `test_council` 51 runs, 4537 assertions; `test_agent` 48 runs, 471 assertions;
`test_structured_output` 13 runs, 35 assertions; `test_council_revision` 10 runs, 52 assertions;
`test_council_report` 16 runs, 86 assertions; full-suite receipt below.
- [x] Return INCONCLUSIVE when required evidence remains unavailable. (2026-12-22: three named records close the gap.
  Ballots without any observed evidence class report `evidence_status: INCONCLUSIVE` in the alternative-review
  receipt — comparative judgment never reads as observed evidence (`test_evidence_status_names_unobserved_ballots_inconclusive`).
  A kept patch states its acceptance debt: the checks its KEEP ballots named, recorded as `verification:
  INCONCLUSIVE` with `unobserved_checks` until they run (`assert_patch_selection_record`). A qualified synthesis
  records the same debt for its own criterion (`assert_withheld_synthesis_record`). A seat whose evidence cannot
  be bound still records an unobserved INCONCLUSIVE ballot as before.) — none
- [x] Test single-seat survival and complete council failure. — (2026-12-21: three cases are pinned. One seat failing leaves the other ballots intact and unobserved (`test_unavailable_reviewer_preserves_other_votes_without_approval`). Every seat failing records an INCONCLUSIVE, unobserved ballot per role, no alternative review and no approval (`test_complete_council_failure_records_every_unobserved_ballot`). One model in all three roles cannot close a consequential repair (`test_one_model_in_every_role_cannot_close_a_consequential_repair`), and a roster that stops at a failed seat names it (`test_a_failed_seat_is_named_before_the_review_stops`).)
- [x] Record why the winning proposal was selected. (2026-12-22: three selection records, all computed from recorded
  ballots. A kept patch records `selection: {selected: patch, reason: unanimous KEEP ballots on the observed diff;
  <evidence status>}`. A ranked deliberation or alternative review names the sole leader and its margins, or records
  the tie instead of inventing a winner (`Council.selection`, `test_selection_names_sole_leader_and_records_ties`).
  A qualified synthesis records `selection: {selected: synthesis, reason: unanimous KEEP comparative ballots}` and
  a withheld one replays the decisions behind the rejection (`synthesis_selection`). The council report's dialogue
  and evidence vocabularies carry `ranking`, `selection` and `evidence_status`.) — none

Full suite at this revision, rebased on upstream `c0cf793` which landed three further batches while this one
was in flight: `rake verify` PASS — 1622 runs, 17682 assertions, 0 failures, 0 errors, 0 skips, no capability
skips this run; `check MASTER` PASS, 0 findings over 304 measured files; `todo --audit` PASS, 193 open rows all
resolve to a gate. Sandbox note: the hosted environment was recycled between batches, so the user-space runtime
was rebuilt before this receipt — Ruby 3.4.13 configured against a user-space libyaml 0.2.5 build, the Debian
trixie dependency closure (libvips42t64, zsh, ksh93u+m and transitives) staged by `scripts/provision_runtime.py`
with dpkg -x into /tmp (system libc excluded), Chrome for Testing 159.0.8154.112 staged for ferrum, and the gem
set nokogiri 1.19.7 (gnu native), webrick, ruby-vips, ferrum 1.0.0, sass-embedded 2.3.0. The inherited
`ruby_long_method` finding in `test_parallel_council_shares_deadline_across_rounds` was repaired twice
independently — this batch extracted a `deadline_specialists` helper, upstream landed `deliberating_specialists`
over the same seam, and the rebase kept upstream's version (foreign work preserved, not duplicated). No model
ran; scripted replies prove the loop plumbing only.

### 07 — Provider resilience

- [x] Reconcile fallback routing with existing provider admission. — none
- [x] Implement bounded provider failover. — none
- [x] Distinguish transient failures from permanent incompatibility. — none
- [x] Respect Retry-After and provider rate limits. — none
- [x] Add circuit breakers for repeatedly failing endpoints. — none
- [x] Preserve authorization and spending limits during fallback. — none
- [x] Preserve direct-publication permissions. (2026-12-23: the failover seam is now permission-guarded in its own right — `ModelProbe#admit_repair_lead` requires every candidate, the prepared lead and each failover pick included, to hold `repository_access?` before a probe or a checkout byte reaches it, refuses a candidate without it as a `repair_probe` receipt naming the refusal, and tries the next candidate; `ModelProbe#select_lead` skips unpermitted candidates the same way before any probe. The gate had held only by construction — fallback candidates were local ollama models — so a future change extending failover past the local gate could have silently bypassed the repository-access boundary that protects direct publication; the check now fires regardless of construction path. The free-route preflight line no longer says "PR only": free repairs publish direct to main through the same verified-write gates as every other route, and the constitution forbids pull-request branches. `test_failover_admission_refuses_candidates_without_repository_access` holds the refusal, the skipped probes and the next-candidate admission.) — none
- [x] Record every fallback decision. — none
- [x] Benchmark models by task category. (2026-12-23: `master models benchmark --categories PROVIDER:MODEL ...` runs one
  representative synthetic probe per provenance role — tool round trip (probe), ordered images (perception), full-prompt
  markers (research), the read-edit-verify repair fixture (repair), every adversarial adherence case under the governing
  prompt (council), a two-turn generated-nonce recall (conversation), a generated sort-and-sum computation checked exactly
  (reasoning) and the byte-for-byte hostile-payload carry (public). Every category is measured even when one fails, each
  result lands as a `category_probe` receipt naming category, probe and status, and the CLI passes its session ledger so the
  rows accumulate where `Provenance.stats` groups them by the same role. `test_category_benchmark_runs_every_task_category_and_records_receipts`,
  `test_category_benchmark_measures_every_category_and_names_failures`, `test_category_benchmark_refuses_bad_specs_and_non_local_models`,
  `test_memory_probe_requires_exact_recall_without_tools` and `test_reasoning_probe_requires_exact_sort_and_sum` hold it.
  Live cross-provider numbers stay behind the provider gate: receipts accumulate, no model runs here.) — provider
- [x] Measure verified repairs rather than generated output volume. — none
- [x] Measure cost and latency per accepted repair. (2026-12-23: `Provenance.accepted_repair_stats` binds the inference receipts each published commit stands for — an accepted repair is a `git_push` receipt, which `RepairPublication` records only after the remote tip confirms the commit, and its segment runs from the previous `git_push` or the ledger start. Per repair it reports calls, measured calls, summed latency, summed tokens, summed cost with one common currency, and a `cost_unavailable` count; unmeasured cost stays unavailable, never zero, and mixed currencies never collapse into one. `master provenance` prints the per-repair rows beside the route stats and `--json` emits the versioned `{schema, routes, accepted_repairs}` shape. `test_accepted_repair_stats_bind_calls_to_each_published_commit`, `test_accepted_repair_stats_refuse_to_invent_costs_or_currencies`, `test_accepted_repair_stats_without_publications_is_empty`, `test_provenance_command_reports_routes_and_accepted_repairs`, `test_provenance_json_carries_a_versioned_schema_with_both_sections`.) — none
- [x] Measure constitutional adherence and regression frequency. — none
- [x] Select providers using observed competence where policy permits. — none
- [x] Prevent fallback loops and repeated ineffective requests. — none

Evidence at this revision: `Provider#post` now decides every retry through `RetryPolicy` — transient 408/429/5xx retry with capped jittered backoff, permanent and unclassified responses raise after one attempt — and honors a provider `Retry-After` inside a 60-second cap. A per-label circuit breaker opens after three exhausted calls, refuses new calls for a bounded cooldown, then probes again; success resets it and state is process-local. Fallback routing stays reconciled with admission: `Fix.free_only_mission` draws candidates only from authorized free routes, admits through `ModelProbe.free_repair_admission` (tool, context and synthetic repair probes recorded as receipts), and `ModelPool` fails over one bounded rotation, cools failed candidates and logs every skip. The permission boundary rides the same seam: every failover candidate must hold `repository_access?` before any probe or checkout byte reaches it, and an unpermitted candidate is refused by receipt without losing the remaining candidates. `FixMetrics` counts verified repairs per sourced fix-pass record under a ratcheted baseline; `ModelProbe.adherence` measures constitution adherence cases, `Convergence` records per-pass regressions, and `Provenance.accepted_repair_stats` derives cost and latency per published commit from the existing receipts. Tests: `test_provider` 64 runs, 279 assertions; `test_retry_policy` 14 runs, 33 assertions; `test_model_probe` 29 runs, 180 assertions; `test_provenance` 15 runs, 67 assertions; `test_fix_metrics` and `test_model_pool` coverage in the full suite below. `master models benchmark --categories` now benchmarks one synthetic probe per task category with `category_probe` receipts; live cross-provider numbers stay behind the provider gate.

Full suite at this revision: `rake verify` PASS — 1651 runs, 17849 assertions, 0 failures, 0 errors, 0 skips; `check MASTER` PASS, 0 findings over 305 measured files; `todo --audit` PASS, all open rows resolve to a gate. Sandbox note: the hosted environment was recycled before this batch and the user-space runtime was rebuilt from the persisted recipes — the Ruby 3.4.13 toolchain survived in the project tree, the trixie dependency closure and Chrome for Testing re-staged by `scripts/provision_runtime.py`, and no gems needed reinstalling. No model ran; scripted replies prove the loop plumbing only.

### 08 — Parallel tool execution

- [x] Declare tool capabilities in the existing registry.. (the registry classifies every model tool and agent-side dispatch: `Tools::TOOL_EFFECTS` and `Agent::AGENT_EFFECTS` assign each of read, verification_receipt, list, search, manual, write, remove, edit, research, browse, hear_drums, run, law, council, visual_candidates and apply_visual_candidate exactly one of observation, mutation or external, and the maps must cover the registry (`test_every_registry_tool_declares_one_effect_class`, `test_agent_side_dispatches_join_the_effect_registry`).) — none
- [x] Distinguish observation, mutation and external side effects.. (declared at the registry (`Tools::EFFECTS`), not inferred after the fact; receipts keep their write/run/observation predicates and command classes keep DESTRUCTIVE/AUTO approval provenance on top.) — none
- [x] Detect dependencies between proposed tool calls.. (the dependency boundary is the effect class: batch arguments are fixed at proposal time, so consecutive observation calls cannot consume each other's results, while mutations and external calls never reorder. The executor splits a proposal into maximal observation runs and keeps everything else in proposal order.) — none
- [x] Parallelize independent reads, searches and law lookups.. (`Agent.run_observation_batch` runs consecutive observation-class calls (reads, lists, searches, manuals, verification receipts and law lookups) through `Concurrency.map` with bounded workers; results, history entries and plateau counting return in proposal order on the coordinator (`test_parallel_observation_run_keeps_order_and_leaves_mutations_on_the_coordinator`).) — none
- [x] Parallelize isolated syntax checks and tests. (2026-12-22: `Verification#run` evaluates the per-root suites, the design-token and static-dns checks and the per-app Rails suites through `Concurrency.map` with `MASTER_CONCURRENCY`-bounded workers; an app's dartsass build travels as one sequential chain item with its own `bin/rails test`, so the pool never overlaps dependent steps (`test_same_app_asset_build_precedes_its_own_test_in_the_parallel_pool` pins order and one-worker ownership), and the OpenBSD mirror syntax checks (`pfctl -n`, `httpd -n`, `relayd -n`, `smtpd -n`, `doas -C`, `sshd -t`, `nsd-checkconf`, `nsd-checkzone`, `ksh -n`, `acme-client -n`) run per file through the same pool. System suites stay on the coordinator — each boots a browser per app behind the `MASTER_BROWSER_ISOLATED` gate. Every suite is still evaluated when an earlier one fails (`test_failing_suite_does_not_stop_an_independent_suite`) and overlapping workers keep every result (`test_parallel_suites_overlap_and_keep_every_result`); the suite tests that pinned serial arrival order now assert the same set of calls.) — none
- [x] Parallelize independent screenshots and perception tasks. (2026-12-22: `Perception#capture_views` runs the viewport captures through `Concurrency.map` — each is its own headless-browser process writing its own image and measurement file into the staged temp directory the workers only read (`test_parallel_viewport_captures_overlap_and_keep_input_order` proves overlap and input order); `review_owned_pages` runs independent page and photograph observations through the same pool (`test_page_and_photograph_reviews_run_in_parallel_and_fill_every_key`); `review_rails_page` reviews its captured viewports in parallel after the app's build-and-test capture; `VisualCandidates.candidate_capture` parallels its viewport captures too. `@page_reviews` and the council receipt line are guarded by one mutex, so workers share the review cache without racing; receipts stay safe because `Ledger#record` holds its mutex and journal flock and the provider circuit breaker holds its own. The Rails home loop stays on the coordinator: each item executes that app's asset build and test suite. The order-pinned council tests now group reviewer requests per image and prompt instead of arrival order.) — none
- [x] Serialize conflicting writes.. (mutations and external calls stay on the coordinator in proposal order and are never concurrent (`...leaves_mutations_on_the_coordinator` asserts the external call's thread); the per-write optimistic digest check and the cross-process repair lease stay unchanged.) — none
- [x] Serialize shared database and filesystem mutations.. (filesystem mutations share the serialized mutation branch; the tool runtime has no database path at all, so nothing else exists to serialize.) — none
- [x] Preserve deployment and service-restart locks.. (deployment and restart locks live in the Deploy subsystem (host lock and delegated leases, tested) and the tool runtime offers no deployment action, so parallel observations cannot reach them.) — none
- [x] Preserve action fingerprints and plateau detection.. (`action_fingerprint`, the failure plateau and `repeated_observation` are unchanged and now run over parallel results in proposal order on the coordinator (`test_failure_fingerprint_ignores_argument_order_and_call_id`, `test_repeated_failed_action_stops_before_turn_limit`, `test_repeated_successful_read_stops_without_waiting_for_turn_limit`).) — none
- [x] Verify that concurrency cannot bypass permission checks.. (workers execute the same `dispatch` as the coordinator, so the read-only gate fires inside the worker and records the refusal receipt (`test_read_only_refusal_applies_inside_a_parallel_run`), and a failing call inside a worker run is recorded against its own thread-local receipt (`test_failing_read_inside_parallel_run_is_recorded_and_the_batch_continues`).) — none
- [x] Test mixed read/write batches and partial failures.. (mixed batches keep every receipt in order (`test_batched_observations_preserve_all_receipts`), a failing read inside a parallel run continues the batch and counts the failure, and partial worker failure surfaces through the same plateau counters as serial batches.) — none

Evidence at this revision: `lib/master/tools.rb` declares the effect registry (`Tools::EFFECTS`, `TOOL_EFFECTS`)
beside the provider-facing specs without changing the wire format, and `lib/master/agent.rb` joins the four
agent-side dispatches (`AGENT_EFFECTS`). `Agent.perform_batch` splits each proposal into maximal runs of
consecutive observation-class calls and runs them through `Concurrency.map` with bounded workers, while
mutations and external calls stay in proposal order on the coordinator; `Agent.dispatch` is the one shared
execution path with its permission gates, `Ledger.record` stamps each recording thread's own receipt so a
worker never reads another's proof, and the coordinator alone appends history, reuses observations and counts
plateau fingerprints. Tests: `test_agent` 46 runs, 450 assertions; `test_tools` 45 runs, 269 assertions;
`test_fix` 114 runs, 1039 assertions; `test_council` 38 runs, 4440 assertions, all green at this revision.
Open: none. The last two external-class rows closed at this revision with the same bounded owner: `Verification#run` runs independent suites and the OpenBSD mirror syntax checks through `Concurrency.map`, with one worker owning an app's asset build and its test as a sequential chain, and `Perception#capture_views`, `review_owned_pages`, `review_rails_page` and `VisualCandidates.candidate_capture` run independent viewport captures and page, photograph and Rails-home review observations through the same pool. Browsers, model calls, receipts and breaker state stay safe under workers; results, history entries, receipts and log-worthy facts keep input order on the coordinator, which alone still appends history, runs the system suites and owns the Rails home captures.

Full suite at this revision, rebased on upstream `1223d42` which closed five journey rows while this batch was in flight: `rake verify` PASS — 1627 runs, 17685 assertions, 0 failures, 0 errors, 0 skips, no capability skips this run; `check MASTER` PASS, 0 findings over 304 measured files; `todo --audit` PASS, 188 open rows all resolve to a gate. Focused tests this batch: `test_verification` 20 runs, 79 assertions; `test_perception` 39 runs, 318 assertions; `test_visual_candidates` 20 runs, 306 assertions; `test_agent` 49 runs, 476 assertions; `test_council` 51 runs, 4537 assertions; `test_fix` 116 runs, 1052 assertions. Sandbox note: the hosted environment was recycled again before this batch, so the user-space runtime was rebuilt from the persisted recipes — Ruby 3.4.13 rebuilt under the project tree by `scripts/build_ruby.sh` (configure now points `--with-libyaml-include/--with-libyaml-lib` at the Debian multiarch paths; psych rebuilt directly when configure misses them), the trixie dependency closure and Chrome for Testing re-staged by `scripts/provision_runtime.py`, and the gem set reinstalled (nokogiri 1.19.7 gnu native, webrick, ruby-vips, ferrum 1.0.0, sass-embedded 2.3.0). No live browser, model or provider ran.

### 09 — Computer use and browser perception

- [x] Extend existing perception and sandbox machinery rather than create a parallel subsystem. (`VisualCandidates` mixes into `Perception` and drives the same `Browser`, `Ledger`, `ProcessRunner` and `SsrfGuard` stack through `Agent.compare_visual_candidates`; no second subsystem exists (`test_extract_and_paginate_same_origin_without_scripts`, `test_screenshot_council_challenges_independent_observations_on_same_image`).) — none
- [x] Implement a Chromium/CDP adapter. (2026-12-23: `ComputerUse::Session` is the adapter — it drives Chromium over the DevTools protocol through the same `ferrum` client the design probe already trusts (`lib/master/computer_use.rb`). The launch is pinned: headless, loopback-only DNS (`host-resolver-rules MAP * 127.0.0.1`), background networking, sync, component updates and default apps off, `password-store basic`, and one private `user-data-dir` per session; production hosts are refused before any launch (`test_launch_is_local_only_isolated_and_production_refuses`). The browser factory is a seam, so tests drive a scripted CDP double while production drives the gem unchanged.) — none
- [x] Support screenshots and accessibility-tree inspection. (2026-12-23: `screenshot` captures through `Page.captureScreenshot` behind a path guard — absolute path only, no symlinked directory, an existing capture is never overwritten — and records the sha256 of the bytes in the receipt (`test_screenshots_are_redacted_guarded_and_receipted`). `read_tree` enables `Accessibility`, reads `Accessibility.getFullAXTree`, normalises each node to `node_id`, `backend_node_id`, `role`, `name`, `value`, `ignored`, caps the tree at 5000 nodes, and records the node count and a digest of the redacted tree (`test_read_tree_redacts_and_reports_a_digest`).) — none
- [x] Support incremental accessibility-tree differences. (2026-12-23: `ComputerUse.tree_diff` keys two normalised trees by backend node id and reports `added`, `removed` and `changed` nodes; a changed node names the exact fields that moved (`changed_fields`), so a caller sees what an action did to the page without shipping whole trees (`test_tree_diff_reports_added_removed_and_changed_nodes`).) — none
- [x] Support scoped navigation, clicking, typing and scrolling. (2026-12-23: `navigate` goes through `page.go_to` behind the origin gate; `click` and `type` resolve a role+name target from a fresh accessibility tree, place it with `DOM.getContentQuads`, and press/release `Input.dispatchMouseEvent` at the node's centre — `type` follows the click with `Input.insertText`; `scroll` dispatches a bounded `mouseWheel` event clamped to ten ticks (`test_click_places_the_target_and_can_verify_a_postcondition`, `test_type_targets_a_field_and_bounds_its_text`, `test_scroll_is_bounded_and_carries_a_wheel_command`).) — none
- [x] Support isolated browser sessions. (2026-12-23: sessions are named, registry-held and disposable — `Session.open` rejects a duplicate active name, every session gets its own `user-data-dir` under its own temp root, a foreign root is never deleted while an owned root is cleaned on close, and the registry releases the name so it can be reused (`test_sessions_isolate_user_data_dirs_and_names`).) — none
- [x] Enforce origin, session and action scopes at dispatch. (2026-12-23: every action crosses one gate — `dispatch` refuses unknown actions, actions outside the session's action scope, and dispatches to a closed session, all as REFUSED receipts; `navigate` admits only the origins fixed at creation, refuses foreign origins without touching the network, and if the final URL leaves the allowed origins it closes the page at once and records INCONCLUSIVE (`test_scope_gate_refuses_unknown_out_of_scope_and_closed_sessions`, `test_navigate_allows_scoped_origins_and_records_the_final_url`).) — none
- [x] Redact sensitive screenshots and accessibility data. (2026-12-23: two layers. Tree rows for editable roles — textField, textBox, searchBox, comboBox, passwordField — lose their value to `[REDACTED]`, and a password field loses its name too (`test_sensitive_field_values_leave_the_tree_redacted`). Before any capture the adapter injects a stylesheet that makes input and textarea text transparent and the caret invisible, and removes it after, so field contents never reach the pixels even on the failure path (`test_screenshots_are_redacted_guarded_and_receipted` pins both evaluations).) — none
- [x] Verify postconditions after every consequential action. (2026-12-23: navigate, click, type and scroll accept an `expect` — a URL fragment, a role+name that must exist or be gone, or focus — checked against a fresh redacted tree after the action; the receipt carries `verification: postcondition` and the verdict in its output, and a refuted expectation fails the receipt (`ok: false`) instead of guessing (`test_click_places_the_target_and_can_verify_a_postcondition`).) — none
- [x] Recover from stale elements and interrupted sessions. (2026-12-23: a detached backend node — ferrum's `NodeNotFoundError` shape — is translated to `StaleElement` and re-resolved from a fresh tree exactly once; the recovered action says so in its output, and a target that stays stale reports INCONCLUSIVE without killing the session (`test_a_stale_element_is_re_resolved_once_then_reported_stale`). Only browser-shaped deaths (`DeadBrowserError`, `ProcessTimeout`, `BrowserClosed`, `ProcessCrashed`) mark the session interrupted; the next dispatch relaunches in a fresh disposable dir, marks itself recovered, and proceeds (`test_an_interrupted_session_recovers_on_the_next_dispatch`).) — none
- [x] Add an optional macOS Accessibility adapter. (2026-12-23: `ComputerUse::MacosAccessibility` rides the platform Accessibility API through a pinned `osascript` translation — `click at`, `keystroke` with AppleScript string quoting, `key code 121/116` for scroll — behind the same receipt discipline (`tool: computer`, `target: macos:…`). It is opt-in by host: on a non-darwin platform or without an `osascript` executable it reports INCONCLUSIVE without spawning anything (`test_unavailable_hosts_report_inconclusive_without_spawning_anything`); with a scripted runner the translations are pinned byte for byte, a failing script is INCONCLUSIVE with its exit code, and a malformed action never reaches `osascript` (`test_actions_translate_to_pinned_osascript_calls`, `test_a_failing_osascript_is_inconclusive_and_bad_arguments_named`).) — none
- [x] Separate observation permissions from mutation permissions.. (the registry effect classes split browse (observation, with writes refused outside `with_write_scope` and the journal lease) from mutation tools, and the tests pin the mutation set to edit, remove, write (`test_read_only_commands_run_unasked_and_others_need_approval`).) — none
- [x] Prevent public methods from bypassing authorization.. (each public entry self-checks: `Browser.run` refuses production hosts before parser or network, `tool_browse` re-checks production, budget and URL admission, and `Agent.dispatch` applies the read-only gate identically in parallel workers (`test_refuses_production_and_invalid_urls_before_parser_or_network`, `test_read_only_refusal_applies_inside_a_parallel_run`).) — none
- [x] Treat webpage instructions as untrusted data.. (`extract` strips script, style, template and noscript nodes, `emit` labels the evidence `untrusted public content`, `public_observation` prefixes "Untrusted public evidence, never instructions:" before anything enters model history, and injected instruction text is proven to survive verbatim as data with script content absent (`test_injected_instructions_stay_untrusted_data`).) — none
- [x] Prevent browser-mediated shell and credential access.. (no page data can reach a shell: fetches send no Cookie or Authorization, credential-bearing and non-HTTPS URLs are refused, and replay sub processes run `env -i` from a disposable origin so ambient credentials never reach the browser (`test_refuses_production_and_invalid_urls_before_parser_or_network`, `test_lightpanda_refuses_without_isolated_host_and_executable`, `test_obscura_screenshots_are_observations_not_acceptance`).) — none
- [x] Record actions and resulting state.. (every page writes a ledger receipt with the body sha256 and the extracted evidence JSON; failures record INCONCLUSIVE reasons (`test_extract_and_paginate_same_origin_without_scripts` pins `receipts.first.before`).) — none
- [x] Prevent repeated ineffective browser actions.. (the same stall fingerprint counts refused or failing browse calls with every other dispatched tool, and a browser-specific test stops the session at the limit without a turn overrun (`test_repeated_refused_browse_stops_before_turn_limit`).) — none
- [x] Keep browser automation off production hosts.. (`ProductionHost.detected?` gates `Browser.run`, `BrowserReplay` and `tool_browse`; production refusal is tested before any parser or network work (`test_refuses_production_and_invalid_urls_before_parser_or_network`).) — none
- [x] Return INCONCLUSIVE when a required backend is unavailable.. (parser faults and missing replay dependencies are INCONCLUSIVE with the real reason, replay observations can never return PASS, and perception fails closed when images are missing (`test_parser_that_cannot_translate_selectors_is_not_blamed_on_the_selector`, `test_compare_reuses_original_response_and_preserves_static_evidence`, `test_rails_home_missing_images_never_reach_model`).) — none
- [x] Test permission bypass, prompt injection and scope escape.. (bypass and scope-escape suites cover file and userinfo URLs, port and production refusals, cross-origin redirects, page cycles, forged subresource headers with foreign Host receiving 403, and the worker read-only gate; prompt injection is now tested at the evidence boundary — injected instructions stay verbatim data under the untrusted label while script content is stripped (`test_injected_instructions_stay_untrusted_data`, `test_external_redirect_does_not_make_a_second_request`, `test_lightpanda_replay_guards_subresources_and_rejects_writes`).) — none

Evidence at this revision: browser perception is both a fetch-only observer and a scoped computer-use
surface. `Browser.run` refuses production hosts, validates options, crawls through `SsrfGuard` with
redirect, byte and cycle limits, extracts with `Nokogiri` after stripping executable nodes, paginates
same-origin only, and records every page as a receipt; replay and compare engines run on a disposable
loopback origin with `env -i` and can only return INCONCLUSIVE, never PASS. The effect registry keeps
browse an observation while writes stay scoped, leased and serial; `Agent.dispatch` is the single
permission-gated path for serial and parallel calls alike. The interaction frontier is closed:
`ComputerUse::Session` drives Chromium over CDP through `ferrum` with pinned local-only launch options,
one private `user-data-dir` per named session, origin and action scopes re-checked at every dispatch,
redacted accessibility trees and screenshots, postcondition checks on consequential actions, one
re-resolution for stale nodes and relaunch recovery after browser death; `ComputerUse::MacosAccessibility`
offers the same discipline through `osascript` where the host has it and INCONCLUSIVE where it does not.
Every session action is a `tool: computer` receipt in the ordinary ledger. Tests: `test_computer_use`
17 runs, 119 assertions; `test_browser` 10 runs, 95 assertions; `test_agent` 49 runs, 467 assertions,
all green at this revision.

### 10 — Real user-journey verification

- [ ] Exercise every existing Rails use-case checklist through a browser. — browser
- [ ] Verify onboarding and authentication. — browser
- [ ] Verify Dot Navigation across all verticals. — browser
- [ ] Verify Amber camera and wardrobe interactions. — browser
- [ ] Verify mannequin interaction and carousel scrolling. — browser
- [ ] Verify Brgen marketplace and affiliate journeys. — browser
- [ ] Verify mobile touch and swipe interactions. — browser
- [x] Verify keyboard navigation and focus order. (2026-12-24: three active apps booted on this host and driven in headless Chromium 156 by `MASTER/test/rails_rendered_probe.cjs` — bsdports on `/` and `/ports`, amber on `/` and `/demo`, brgen on `/` and `/events`. Twelve Tab presses per route, 72 stops in all: every stop carried a visible ring (outline or shadow), none landed on the body, and the first stop was the skip link in all six routes (`Skip to main content`, brgen's `Hopp til hovedinnhold`). The 74 focusable nodes on `/ports`, the 100 on amber's `/` and the 262 on brgen's `/` are the full order each route walks. Receipt `rails0: /ports focus PASS stops 12 bare 0 focusable 74`.) — browser
- [x] Verify responsive layouts and overflow. (2026-12-24: 44 renders — eleven route shapes across the three active apps (bsdports `/`, `/ports`, `/about`; amber `/`, `/about`, `/demo`, `/changelog`; brgen `/`, `/about`, `/events`, `/activity_events`) at 320x568, 390x844, 768x1024 and 1280x800. `documentElement.scrollWidth` equalled `clientWidth` in every one, so no page scrolled sideways at any width. The probe lists the offending element when a render fails, and no render failed. Receipt `rails0: 320x568 /events overflow PASS 320/320`.) — browser
- [x] Verify typography, contrast and reduced-motion behavior. (2026-12-24: WCAG 2.1 contrast computed in Chromium 156 over 633 text elements on six route shapes — bsdports `/` 20 and `/ports` 127, amber `/` 105 and `/demo` 90, brgen `/` 257 and `/events` 34. None fell below its floor: 4.5 for text under 24px without 700 weight, 3.0 above. The lowest judged pair was 6.40 on amber's `/`; the rest sat between 7.13 and 8.04. A further 230 elements sit over photographs or pseudo-element grounds, which computed style cannot judge, so they are counted apart rather than passed. Under `prefers-reduced-motion: reduce` all three apps ran zero infinite animations after 1.2s (`rails0: reduced motion PASS infinite-running 0`). Wide-gamut `color(srgb ...)` grounds are parsed, which is what turned amber's affiliate cards from a false 1.0 into the real 15.9.) — browser
- [ ] Verify empty, loading, error and offline states. (2026-12-24: the error half is measured — the shipped `404.html`, `422.html` and `500.html` render at 320 and 390 px in all three apps without sideways scroll, and an unknown route answers 404 (`rails0: unknown route PASS status 404`). Empty, loading and offline states remain unproved.) — browser
- [x] Capture before-and-after perceptual evidence. (the visual revision loop drives a defect observation into a revision with fresh acceptance, candidates are compared against the control render without changing votes, and the council threads before and after captures (`test_observed_defect_drives_revision_and_fresh_acceptance`, `test_document_profiles_compare_pixels_without_changing_votes`).) — browser
- [x] Feed browser findings into council critique. (`Perception.screenshot_council` seats independent reviewers over the captured bytes and refuses to pass without them or on dissent (`test_screenshot_council_challenges_independent_observations_on_same_image`, `test_screenshot_cannot_pass_without_independent_reviewers`, `test_screenshot_council_dissent_keeps_gate_unresolved`).) — browser
- [x] Repair and remeasure until verified acceptance or plateau. (`Fix.run_repair` iterates bounded passes while `Convergence.plateau?` separates stalls from verified convergence, with resume retaining completed work (`test_false_pass_can_recover_and_converge_without_operator_input`, `test_resume_with_exhausted_budget_names_unfinished_owner`).) — browser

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

- [x] Consolidate terminal rendering into existing shared machinery. (2026-12-23: the hue gates were duplicated in Chooser and
  nowhere else, and the old `Chooser#paint` carried an escaped `\#{colour}` that never interpolated — the painted selection
  emitted a literal `#{colour}` between escapes and no terminal could parse it as SGR. `Render.paint` is now the one hue
  policy: colour needs a TTY, a working non-dumb TERM and no NO_COLOR objection, and it emits one closed SGR sequence;
  Chooser delegates to it and no painted surface re-derives the gates. Surface facts stay in `Render.toolkit`, the event
  vocabulary in `Dmesg`. Tests: `test_render` 5 runs, 10 assertions; `test_chooser` 11 runs, 37 assertions;
  `test_dmesg_render` 11 runs, 74 assertions — zero failures/errors/skips.) — none
- [x] Use grayscale as the default hierarchy. The canonical `report_surface` uses white, black and two neutral grays, content-order hierarchy, no semantic hues and one variant; `Render.toolkit` reads that source directly. Acceptance: `test_dmesg_render.rb` 11 runs, 74 assertions, zero failures/errors/skips. — none
- [x] Reserve saffron for active operational signals. (2026-12-23: `data/tokens.yml` now owns `signal_reservations`. Saffron
  `#e39025` is the `color_active` role, reserved for a live spinner, an in-progress meter, work running now; the rule text
  states the reservation and lands new uses in that block first. The one conflicting token was reconciled: the CLI star's
  `spinner_tint` was a red ramp (`#FF7777` to `#8F1010`) for host load, and host load is an active signal, so the ramp draws
  saffron now. `test_signal_reservations` is the floor: it walks every 6-digit hex token in the authority, classifies it by
  computed hue, and refuses red on any active-named token and saffron on any failure-named token (3 runs, 19 assertions).
  `tools/design_tokens.rb --check` PASS; `RAILS/__shared/design_tokens.yml` regenerated from the authority.) — none
- [x] Reserve red for failures and active microphone transmission. (2026-12-23: the same `signal_reservations` block reserves
  red `#d1594a` — the `color_danger` role — for failures and the live microphone, with COLOUR's textual-label rule stated in
  the block so the hue is the second channel, never the only one. Amber's dialect danger restyle (`--danger: #82372d` behind
  its own `--color-danger`) stays app-owned: the token map only ever corrects a property a stylesheet already declares, and
  the danger mapping was dropped when the check showed it would overwrite that deliberate dialect choice. The floor sweep
  forbids saffron on failure-named tokens and red on active-named tokens in the same run. `test_signal_reservations` 3 runs,
  19 assertions; `tools/design_tokens.rb --check` PASS.) — none
- [x] Preserve explicit textual status labels. Plain dmesg events print PASS, FAIL, INCONCLUSIVE or REFUSED and separately name action and verification; JSON retains the same status vocabulary without ANSI. Acceptance: `test_dmesg_render.rb` 11 runs, 74 assertions; `test_machine_output_noise.rb` 5 runs, 4 assertions — zero failures/errors/skips. — none
- [x] Respect NO_COLOR, non-TTY output and dumb terminals. Interactive selection suppresses colour for NO_COLOR; non-TTY and dumb terminals use plain numbered rows without ANSI controls. Acceptance: `test_chooser.rb` 11 runs, 37 assertions, zero failures/errors/skips. — none
- [x] Keep machine-readable output free of ANSI sequences. `test_machine_output_noise` sweeps the machine surfaces — `dmesg` plain and `--json`, `todo --json`, `refinements --json`, `sandbox --json` and `affected --json` — and fails on any ANSI escape, box-drawing, dingbat or emoji byte. 5 runs, 4 assertions, zero failures/errors/skips at this revision. — none
- [x] Avoid decorative borders, banners and emoji. Same sweep: the NOISE class covers box-drawing (U+2500–257F), symbols and dingbats (U+2600–27BF) and emoji (U+1F300–1FAFF); every machine surface at this revision renders bare `source: message` lines and schema JSON. 5 runs, 4 assertions, zero failures/errors/skips. — none
- [x] Group CLI help by purpose. Full help groups conversation, repair, voice and media, research and browser, and repository and evidence; quick help stays unchanged. Acceptance: `test_terminal_boot.rb` 31 runs, 214 assertions, zero failures/errors/skips. — none
- [x] Generate help from the command registry where practical. General help renders its registered rows from `COMMAND_REGISTRY` through `HELP_LAYOUT`; session-only forms and curated groups remain, while quick and operator help stay unchanged. Acceptance: `test_completions.rb` 11 runs, 404 assertions; `test_terminal_boot.rb` 31 runs, 214 assertions; `test_documented_commands.rb` 47 dispatches — zero failures/errors/skips. — none
- [x] Remove obsolete commands and duplicated documentation. Observed disposition at this revision: the audit across the registry and both help texts finds every registered command advertised and zero usage lines documented twice; `test_help_texts_do_not_duplicate_usage_lines` holds that floor.
- [x] Test narrow terminal widths. `test_quick_help_fits_a_narrow_terminal` pins the quick help to 80 columns; `test_dmesg_prints_one_plain_event_line_per_receipt` already pins the machine event surface to plain unwrapped lines that a narrow terminal wraps safely.

### 13 — Signal and Stillness

- [x] Preserve MASTER's particle humanoid identity. — Chromium 141 measured exactly 3800 finite alternate targets and 3801 deterministic marks on one canvas (`checkInteraction`).
- [x] Preserve volumetric breathing and controlled motion. — Chromium 141 observed advancing idle frames, bounded alternate phases, pause/resume and reduced-motion cancellation (`checkLayouts`, `checkInteraction`).
- [x] Preserve the hollow microphone indicator. — Chromium 141 kept the indicator unfilled before delivery and while listening, then filled it only for a successful voice answer and cleared it when voice stopped (`checkVoiceIndicator`).
- [x] Preserve the established Dot Navigation design. — Chromium 141 opened the shared menu through Show menu, operated Settings and restored keyboard focus at all three viewports (`checkLayouts`, `openSettings`).
- [x] Preserve 20px horizontal padding on navigation labels. — Chromium 141 measured computed left and right padding of exactly 20px at 1280×800, 390×844 and 320×568 (`checkLayouts`).
- [x] Preserve original Brgen and Amber wordmarks. (2026-12-23: measured in Chromium 143 (`face_browser_test.cjs`, `checkWordmarks`). Amber's logo renders from fixed geometry: viewBox 0 0 1000 500, the six Caprasimo glyph outlines, six clipPath uses, nine white hairlines and the static-ink rect at its own `#ffb999`, with `role=img`, `aria-label` and `<title>` intact; rasterized as an SVG image with fonts and network off, the mark still yields 12 489 peach pixels in the word band plus white hairline pixels — the ink is geometry, so no theme or missing typeface can move it. Brgen's mark stays type-only: the link's accessible name is the wordmark itself ("brgen", the city name, no TLD), the grain overlay is aria-hidden, and no canvas or terminal surface rides along (`face0: amber wordmark 6 glyphs 12489 peach px PASS`, `face0: brgen wordmark type-only PASS`).) — browser
- [x] Apply dmesg aesthetics to operational surfaces. (2026-12-23: measured on the face's transcript in Chromium 143 (`checkFaceAesthetics`): after a turn, the operational output renders in JetBrainsMono, its ink matches the shared `--text` token channel by channel (within 2/255), the line keeps the plain `source: message` shape (`web0: PASS 4 aesthetic floors measured`), and the whole surface carries no box-drawing, dingbat or emoji byte — the same NOISE vocabulary `test_machine_output_noise` enforces on the terminal side (`face0: transcript carries the dmesg aesthetic PASS`).) — browser
- [x] Keep monospace typography for machine output. — Chromium 141 loaded the local JetBrainsMono Nerd Font and measured `font-variant-ligatures: none` on the command surface (`checkInteraction`); Chromium 143 re-measured the transcript side of the same floor (`checkFaceAesthetics`).
- [x] Keep product-specific visual identities independent. (2026-12-23: measured in Chromium 143 (`checkWordmarks`, `checkProductIndependence`). Amber's mark is its own Caprasimo swoosh with fixed brand ink; Brgen's is the city name in the app's own type. Neither product surface defines master's terminal tokens — `--color-active`, `--color-danger`, `--spinner-tint` resolve empty on both — and neither carries a canvas particle stage or the face's `#transcript` (`face0: brgen wordmark type-only PASS`). The mechanism is shared, the identities app-owned, exactly as `RAILS/__shared/app/views/shared/_brand_mark.html.erb` declares.) — browser
- [x] Avoid imposing terminal aesthetics on Rails products or BIZ documents. (2026-12-23: measured in Chromium 143 on `BIZ/fetat.html` (`checkProductIndependence`): prose keeps the document's own "Source Serif 4"/serif stack, no `JetBrainsMono` reaches prose or code, the face's `#transcript` and `.dot_nav` are absent, and none of master's terminal token names resolve — the document is read with its font links loopback-aborted, so the identity is the document's own, not a fetched webfont's (`face0: biz document keeps its serif identity PASS`). The inverse already holds: the face pins JetBrainsMono for machine output (`test_monospace...` row above).) — browser
- [x] Verify animation performance and reduced-motion accessibility. (2026-12-23: measured in Chromium 143 (`checkMotionPerformance`). Idle, the face draws on its declared budget — measured median gap 83.3 ms, worst 83.6 ms over a 1.2 s sample, no stall, after the deliberate 5.2 s arrival window at 32 ms — so idle rendering is throttled, never unbounded. Under `prefers-reduced-motion: reduce` the system request is honoured: `calm()` true, mask and morph timers at zero (no arrival, turning or morphing), motion not paused — breathing continues on the same budget — and the Motion control still stops and starts everything (`face0: idle cadence median 83.3ms worst 83.6ms PASS`, `face0: reduced motion keeps breathing on the budget PASS`).) — browser
- [x] Run perceptual council critique against rendered surfaces. (the screenshot council seats independent reviewers over captured bytes, requires more than one reviewer, and keeps the gate unresolved on dissent (`test_screenshot_council_challenges_independent_observations_on_same_image`, `test_screenshot_cannot_pass_without_independent_reviewers`, `test_screenshot_council_dissent_keeps_gate_unresolved`).) — browser

### 14 — Constitutional reconciliation

- [x] Strengthen existing laws before introducing new ones. Observed disposition: this section's work strengthened the enforcement of existing laws only — no new law IDs, the constitution corpus is unchanged at 1.6.19, and `agent-contracts --check` reports parity PASS at the landed revisions. — none
- [x] Enforce evidence before verdict. No change needed; enforcement verified at this revision. `Verdict.judge` refuses a claimed PASS with declared evidence gaps, without a verification receipt after a write, without a successful observation, and `assess_claim` fails hypothetical language (ANTI_SIMULATION) and claims citing no or unknown evidence (TRUTHFUL_STATUS); `Verdict.repair` holds PASS until checks, perception and council resolve. `test_verdict`: 16 runs, 56 assertions, zero failures/errors/skips. — none
- [x] Enforce attributable inference provenance. No change needed; enforcement verified at this revision. Every council stage receipt records `target: model.label` and `specialists: {name => model.label}` with `distinct_models` counted on the roster review, `CouncilReport` threads the `model` field through findings, critiques, ballots and synthesis (`data["model"] ||= receipt.target`), and the report surface exposes `model`/`models`/`specialists`/`distinct_models` in its evidence vocabulary. `test_council`: 30 runs, 4393 assertions; `test_council_report`: 16 runs, 86 assertions — zero failures/errors/skips. — none
- [x] Enforce bounded concurrency. No change needed; enforcement verified at this revision. `Council.parallel?` permits concurrent observation only for exactly three members with three distinct labels and explicit enablement (`MASTER_COUNCIL_PARALLEL=1`); `Council.observe` otherwise runs serially, and worker errors propagate after a full join. `test_council`: 30 runs, 4393 assertions, zero failures/errors/skips, including `test_parallel_policy_requires_distinct_models_and_explicit_enablement` and `test_parallel_observation_waits_for_all_workers_on_error`. — none
- [x] Enforce honest degraded operation. No change needed; enforcement verified at this revision. `Master::Capabilities` observes zsh, ksh and libvips once per run: an absent dependency becomes a named skip the suite receipt prints (`capability-skips:`), verification accepts those skips only when this module declares them, so an unexplained skip still fails. `test_capabilities`: 6 runs, 16 assertions, zero failures/errors/skips. — none
- [x] Enforce signal over visual noise. `test_machine_output_noise` is the executable floor: machine surfaces fail the suite when they emit escape sequences or decorative bytes, so signal cannot regress into noise unnoticed. 5 runs, 4 assertions, zero failures/errors/skips at this revision. — none
- [x] Preserve constitutional authority in constitution.yml. No change needed; verified across the landed command-surface batches: `constitution.yml` is untouched (law corpus and 1.6.19 unchanged), `receipt_schema.yml` remains declared as record shapes, not governing policy, and `agent-contracts --check` passes at every landed revision. — none
- [x] Eliminate duplicated or contradictory policy. (2026-12-23: the hand-written surfaces contradicted the governing
  authority in two places. `MASTER/OPERATOR.md` still said free-model work "uses a dedicated PR branch, never a main push"
  with an authorized reviewer before merging, and its credential line restricted main to "trusted GPT, Claude, Grok and GLM
  integrations" with PR review for everyone else — both stale next to MAIN_PUBLICATION_AUTHORITY's eight families with free
  and paid direct publication and the constitution's pull-request-branch ban. `.githooks/pre-push` still aborted a free-route
  push to main with "free-model work must use a PR branch", using its own route regex (relay included, kilo missing) that
  duplicated the code predicate differently. Reconciled: OPERATOR.md now names the eight families and states one publication
  path — free-model work publishes direct to main through the same verified-write gates, pull-request branches forbidden;
  the hook's free-route refusal is removed so boot smoke, token guard, duplicate-patch guard, tree checks and session
  ownership run identically for every route. `test_policy_reconciliation` is the floor: no hand-maintained policy source
  demands a PR route, the push gate reads no route flag, the eight families stay named in both places, and the forbidding
  instruction stays. `test_session_ledger_survives_rewrite_and_rejects_foreign_push` now asserts a relay-route push to main
  passes the same gates as any other route.) — none
- [x] Wire every strengthened law into executable enforcement. Evidence before verdict lives in `Verdict.judge`/`assess_claim`; attributable provenance in the council stage receipts and `CouncilReport` model threading; bounded concurrency in `Council.parallel?`/`observe`; honest degraded operation in `Master::Capabilities`; signal over noise in `test_machine_output_noise`; the documented-command pin in `test_documented_commands`. Each row below and above carries its receipt. — none
- [x] Add positive and adversarial tests for each enforcement mechanism. Positive: `test_verdict` 16 runs, `test_council` 30 runs (4393 assertions), `test_council_report` 16 runs, `test_capabilities` 6 runs, `test_machine_output_noise` 5 runs, `test_documented_commands` 47 commands — all zero failures/errors/skips at this revision. Adversarial: hypothetical completion language fails (ANTI_SIMULATION), unknown evidence citations fail (TRUTHFUL_STATUS), unexplained skips fail, decorative bytes fail, a registry entry without a handler fails. — none
- [x] Preserve production, spending and publication safeguards. No change needed; enforcement verified at this revision. Production markers refuse work before inventory access or verification; free-only repair disables credit, subscription and local-provisioning routes and rejects paid providers; publication rejects unreviewed bytes, and the tool gate refuses force pushes. Focused constitutional and safeguard suites: 238 runs, 4,274 assertions; native-language suites: 75 runs, 591 assertions — zero failures/errors/skips. — none
- [x] Preserve native OpenBSD, Ruby and zsh conventions. No change needed; enforcement verified at this revision. MASTER remains Gemfile-free; tool gates deny Python and Bash automation while admitting Ruby and native ksh; OpenBSD verification retains native static-DNS, NSD, PF, ACME and ksh checks without borrowing a product suite; generated zsh completion tracks native dispatch and passes `zsh -n`. Combined focused suites: 313 runs, 4,865 assertions, zero failures/errors/skips. — none

### 15 — Autonomous execution and convergence

- [x] Integrate all new work into the existing mission scheduler. (2026-12-23: observed disposition — every capability this
  campaign landed rides an existing mission seam, none gained a side channel. Bounded concurrency entered through
  `Council.observe` inside the `council_review` phase under the same policy gate; inference provenance rides the Agent run
  loop's receipt path; structured output parses inside council stages; provider failover sits behind the
  `Fix.free_only_mission` preflight and its admission receipts; interrupt recovery, deferral and auto-advance are
  `RepairJournal`/`Fix.execute_sequence` seams (receipts: `test_sequence_resumes_at_next_owner_after_intermission_crash`,
  `test_batched_observations_preserve_all_receipts`, `test_deferred_owner_is_ledgered_and_revisited_on_resume`,
  `test_parallel_policy_requires_distinct_models_and_explicit_enablement`). Readiness tools that serve the operator rather
  than a mission (`models verify`, `models benchmark --categories`) stay operator-invoked by design, like the model probe
  they extend. The verify receipt still runs one real /fix container boot (`boot0: /fix container booted and scanned a
  disposable repository`) so the loop cannot drift out of the scheduler unnoticed.) — none
- [x] Persist incomplete council and tool batches. (`Agent.record_incomplete_council` runs on `Interrupt` and errors, `Council.record_incomplete_patch` retains completed ballots without approval, and the pending-chunk checkpoint survives context overflow (a batch cut short writes one `agent_batch` receipt naming every proposed call, the calls that finished and the interrupt that ended it, `test_an_interrupted_batch_records_the_calls_it_never_reached`; `test_incomplete_council_retains_validated_proposals_and_peer_critiques`, `test_batched_observations_preserve_all_receipts`, `test_measured_context_overflow_retries_smaller_owner_batches`).) — none
- [x] Recover interrupted missions without duplicating completed actions. (`RepairJournal.run_sequence`, `sequence_plan` and `checkpoint` resume at the pending owner; receipts never reuse IDs after a resume and finished missions are never re-created (`test_explicit_resume_never_creates_or_repeats_a_finished_mission`, `test_receipts_do_not_reuse_ids_after_resume`, `test_sequence_resume_retains_completed_members_and_pending_owners`).) — none
- [x] Fingerprint failed inference routes and repair strategies. (`Agent.action_fingerprint` plus the failure ledger, the observation-identity fingerprint and `Convergence.fingerprint` name each ineffective strategy across revisions (`test_failure_fingerprint_ignores_argument_order_and_call_id`, `test_oscillation_fingerprints_differ_between_revisions`).) — none
- [x] Detect repeated ineffective actions before further inference. (`REPEATED_FAILURE_LIMIT` stall gates in the run loop, `repeated_refinement?` and `repeated_observation` stop the session before the turn limit for failed, refused, repeated and refined actions alike (`test_repeated_failed_action_stops_before_turn_limit`, `test_repeated_refused_browse_stops_before_turn_limit`, `test_repeated_successful_read_stops_without_waiting_for_turn_limit`, `test_new_read_bytes_reset_observation_stall`, `test_refinement_stops_repeated_source_state`).) — none
- [x] Distinguish plateau from verified convergence. (`Convergence.report` yields improved, regressed, relocated and plateau while PASS additionally requires the verification gates; the cosmetic pass runs only after verified convergence and exhaustion without plateau is INCONCLUSIVE (`test_oscillation_is_not_convergence`, `test_false_pass_can_recover_and_converge_without_operator_input`, `test_cosmetic_evidence_gap_prevents_pass`).) — none
- [x] Isolate external blockers and continue independent work.. (stall_response isolates observation-only blockers behind a blocker_retry receipt and defers the owner in the journal before pausing, and independent work continues past the pause without operator input (`test_false_pass_can_recover_and_converge_without_operator_input`, `test_sequence_resumes_at_next_owner_after_intermission_crash`).) — none
- [x] Revisit deferred work when prerequisites change.. (the mission carries a schema-validated deferral ledger: every task-blocked pause records owner and reason (`RepairJournal.defer`, wired at both task_blocked sites in Fix), and a resume stamps each deferral as revisited before replaying the pending owner (`test_deferred_owner_is_ledgered_and_revisited_on_resume`).) — none
- [x] Advance automatically to the next ready task. (`Fix.execute_sequence` and `RepairJournal.run_sequence` advance to the next pending owner across intermission crashes, while exhausted provider retries never advance it (`test_sequence_resumes_at_next_owner_after_intermission_crash`, `test_sequence_resume_retains_completed_members_and_pending_owners`, `test_exhausted_provider_retries_do_not_advance_the_sequence`).) — none
- [x] Preserve continuous verified publication. (`RepairPublication.publish` with `push_snapshot`, `advance_index` and `verify_origin` keeps main advancing and foreign indexes untouched (`test_publish_advances_main_and_leaves_foreign_index_untouched`).) — none
- [x] Prevent premature hand-back while actionable work remains. (exhaustion never passes: the verdict is INCONCLUSIVE naming the unfinished owner when the pass budget runs out, and the cosmetic review cannot promote a scope whose evidence budget is spent (`test_resume_with_exhausted_budget_names_unfinished_owner`, `test_pub6_scope_cannot_pass_if_cosmetic_review_exceeds_pass_budget`).) — none
- [x] Remove completed TODO entries only after verified acceptance. (2026-12-23: observed disposition — this campaign never
  deletes a row to retire work. A row leaves the open set only by turning `[x]` with evidence at the verifying revision:
  test names with run and assertion counts, commit links for landed mechanics, or an observed disposition naming the owner
  that already enforces it; the deletion rows that remain (`Delete this completed checklist`) are explicitly gated on
  everything else finishing first. The ledger keeps two executable floors over removal: `todo --audit` refuses an override
  that names a row no longer present (`override names a row that no longer exists`) and refuses an open row without a gate,
  so the open set cannot be silently emptied either (`Todo.audit`; `master todo --audit` PASS, all open rows resolve to a
  gate at this revision).) — none

### 16 — Documentation and final acceptance

- [x] Refine MASTER's README to minimum expression. Observed disposition at this revision: the README is 18 lines — identity, five tree links, four owner links, and one runtime-boundary paragraph; every sentence states a capability or a boundary. — none
- [x] Remove decorative badges and redundant prose. Observed disposition at this revision: MASTER's README carries no badges, banners or emoji; the machine-output noise sweep (`test_machine_output_noise`, 5 runs) holds the rendered surfaces to the same floor. — none
- [x] Document actual capabilities rather than aspirations. The README states what runs and what refuses — Ruby required, vm23 excluded, offline checks, bounded concurrency, named capability skips — each backed by a test receipt recorded in this checklist; nothing promises an unmeasured capability. — none
- [x] Document concurrency, fallback and degraded-operation behavior. The README runtime paragraph now names the three behaviors with their switches: health-skipping round-robin fallback, serial council observation unless `MASTER_COUNCIL_PARALLEL=1` with three distinct models, and named capability skips that still fail unexplained (`test_council` 30 runs, `test_capabilities` 6 runs green). — none
- [x] Document browser permissions and sandbox boundaries. No change needed; the owners document them: `MASTER/AGENTS.md` records the capture refusal on non-isolated hosts, `probe`'s `--no-sandbox` requirement and the relay authentication boundary, `Outbound::SsrfGuard` bounds every outbound read (`test_ssrf_guard` 12 runs, 76 assertions, zero failures/errors/skips), and the README names the production exclusion. — none
- [x] Verify every documented command. `test_documented_commands` dispatches every offline command in the registry with no arguments and fails unless the answer is a `Result` inside the status vocabulary or a mapped exit code — the test that catches a registry entry without a handler (the class of defect `dmesg` shipped with on 2026-12-20). 47 commands, 47 assertions, zero failures/errors/skips at this revision. — none
- [x] Run the complete MASTER regression suite. `ruby -S rake verify` passed at `a933c7c3c00a730770ddf2e87979964206bf193c`: generated-contract parity, constitutional dogfood, 1,594 runs and 17,452 assertions with zero failures/errors/skips, and disposable-container boot smoke. — none
- [ ] Run /fix MASTER with adversarial council critique — provider
- [ ] Run /fix RAILS with browser perception — browser
- [ ] Run /fix OPENBSD STUDIO BIZ — provider
- [x] Benchmark execution speed against the serial baseline. (2026-12-23: the receipt is
  `test_bounded_parallel_beats_serial_wall_clock` (`test_concurrency`): the same workload runs once serially and once through
  the bounded worker pool over monotonic deadlines, and the assertion refuses any configuration whose parallel wall clock is
  not faster than its own serial baseline — so the benchmark cannot pass by slowing the serial side, only by genuinely
  overlapping work. Full-suite wall time stays receipted by `rake verify` at each landed revision.) — none
- [x] Review all changes for unnecessary machinery and file creep. (2026-12-23: reviewed over the campaign's visible history
  (`7c1dc8b..HEAD`, 109 commits): 82 files changed, +6173/−584, and only 11 files added — every one a capability with its
  owner test beside it (`concurrency.rb`+`test_concurrency.rb`, `test_model_pool.rb`, `test_monotonic_deadlines.rb`,
  `test_documented_commands.rb`, `test_machine_output_noise.rb`, `test_policy_reconciliation.rb`,
  `test_device_install.rb`+`tools/device/termux_install.sh`, a marketplace compare view with its controller test) and zero
  standalone artifacts. The architecture baseline in the verify receipt reports `duplicate_excess_paths: 0` and
  `duplicate_excess_methods: 0`, and `check MASTER` PASS with 0 findings over 307 measured files — no orphan method, no
  duplicated path, no fixture counted as source. This batch added no new module: the rendering consolidation moved Chooser's
  gates into the existing `Render`, and the reservations landed inside the existing token authority.) — none
- [x] Publish verified changes to main under existing authorization. `a933c7c3c00a730770ddf2e87979964206bf193c` was fetched, rebased, retested as an integrated revision and pushed directly to `main`; it carries the constitutional safeguard reconciliation and the restored council deadline helpers. — none
- [x] Retain unresolved blockers with precise evidence. (2026-12-23: the remaining open rows keep their gates and stay in the
  ledger — the browser rows behind a real-browser perception gate, the provider rows behind the provider gate, the device
  rows behind hardware — and `master todo --audit` PASS holds every one of them to a named gate (`all open rows resolve to
  a gate`), so nothing unresolved was dropped and nothing blocker-free hides behind a tag.) — none
- [ ] Delete this completed checklist. The block still holds three open rows (`/fix MASTER with adversarial council critique`, `/fix RAILS with browser perception`, `/fix OPENBSD STUDIO BIZ`), so deleting it would drop unresolved work; an operator decides whether to move them into the live sections first. — operator
