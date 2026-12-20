# MASTER /fix council critique session — RAILS

- **Date:** 2026-12-18
- **Main model:** this session's own LLM (OpenHands agent), seated as `relay:openhands`. Every seat answered on that one model, so `distinct_models` is 1: the roster is advisory, its agreement is not independent evidence, and no ballot here closes a consequential repair.
- **Constitution:** v1.6.12, Git blob `9dadd3672ba2cfc10c694fb6c6c8a2a9c8314b09`, SHA-256 `945062e5d8c08e44412964dafda509b499ecb9f8aa706eec39d8782ee425d810`, 1,053 lines, read in full before work.
- **Head under review:** `303044c`, plus the working tree this session left.
- **Lane:** Debian 13 sandbox, off-host. Ruby 3.3.14, nokogiri 1.18.2, webrick 1.9.1, ferrum, ruby-vips 2.3.0 against libvips 8.16.1, sass-embedded 2.1.0, node 24.22.3, zsh 5.9, ksh. Nothing ran on vm23, and nothing was installed on a production host.
- **Publication:** MAIN_PUBLICATION_AUTHORITY allows direct publication only for a verified GPT, Claude, Grok or GLM agent with non-free authority. This session cannot verify either from trusted runtime metadata, so it publishes on a dedicated branch and a pull request.

## Task presented to every seat

> `MASTER council critique — RAILS`
>
> Frame: single-model advisory roster critique over the RAILS owner tree. Personas advise; the mission lead owns admission; reviewers never write. Label every finding by area, name one specific problem and the concrete change that solves it, in at most 60 words, and say "not applicable" when a seat has no grounded finding. Never claim a test, scan or render you did not observe; label speculation as speculation.
>
> Tree under review (verified at 303044c): RAILS holds Brgen, Amber, BSDPorts, the MASTER Rails preview and the shared engine (`__shared`). `apps.yml` owns the inventory. The gates measured for this session are below; the contract suite (`RAILS/test/run_all.rb`) is the tree's own regression ledger, with `known_failures.yml` as its accepted-debt register.
>
> Scope areas: the three red contract files and what they say about main; ownership of the brgen/collage styling after `6b2538fb`; the recorded status in `RAILS/TODO.md`; the host job in OPENBSD/mirror that RAILS tooling depends on; subtraction at the repository root.

## Gates measured

Before the critique, at `303044c`:

- `master0: PASS 0 findings; 206 measured, 0 unmeasured, 34 intentional fixtures`
- `master0: INCONCLUSIVE 0 findings; 3421 measured, 422 unmeasured (419 binary, 3 oversized), 0 intentional fixtures`
- `contracts0: 145 file(s), 716 runs, 3 red — ad_visual, rails_stack, repo_hygiene; ledger empty`
- `js0: 113 tests, 113 pass`
- `test0: 1172 runs, 13189 assertions, 7 failures, 1 error, 0 skips (zsh and ksh absent)`

With zsh and ksh installed the MASTER suite left two real reds: `TestBudget#test_repository_has_only_five_project_directories` (`SWEEP.md` at the root) and `IntegrityTest#test_the_walkthrough_notices_each_missing_marker` (amber home). The other six were the missing shells. The first line is `check MASTER`, the second `check RAILS`: the detector floor is clean for every file it can read and cannot reach PASS while 422 files are binary or oversized.

## Council

### Architect — ownership

Commit `6b2538fb` made the collage layout opt-in, but the class list still welds `--brgen` to it, so `takeaway.brgen.no`'s Wolt partner offers wear brgen's identity: centered text, `max-width: 42rem`, 16:9 media. **Change:** emit `--brgen` only when the surface is brgen and `--collage` for the layout. **Landed.**

### QA Engineer — tests

`test_catalogue_links_have_an_action…` pinned the literal `if brgen_surface && !post_feed`, which the collage generalization removed. It failed on a deliberate change and proved nothing about the layout. **Change:** assert the rule (brgen's default collage excludes the post feed; the brgen class is gated on the brgen surface) and add the missing class-gating test. **Landed.**

### Skeptic — evidence

Three contract files were red on main while `known_failures.yml` was empty, so the tree's suite contradicted the tree's ledger. One red was a stale literal, one a Ruby-version scoping, one a real architecture conflict. **Change:** fix, scope and name each; never register the third. **Landed for two, named for one.**

### Maintainer — recorded status

`rails_current_revision_acceptance` was checked, claiming every contract green on one revision, while HEAD's suite ran three red. **Change:** keep the receipt at `02f383f6` + `dc476a54`, append today's measurement and the link to this log. **Landed.**

### Reliability — host job

`OPENBSD/mirror/usr/local/bin/vps_weekly_integrity.sh:36` sources `OPENBSD/lib/ci_lock.sh` and line 46 runs `OPENBSD/checks/health_check.rb`; `f1ef8602` deleted both. Under `set -eu` the Sunday 03:30 job exits before measuring anything, and its CI-lock probe never runs. **Change:** settle OPENBSD ownership. **Outside this tree; named, not landed.**

### Marie Kondo — subtraction

`SWEEP.md` at the repository root is a proposal the budget test refuses (`Expected ["SWEEP.md"] to be empty`), and its own line 51 says it should be deleted when the sweep is done. **Change:** move it under MASTER or delete it on adoption. **Operator decision; named, not landed.**

### Accessibility — motion and reach

Both affiliate stylesheets honour `prefers-reduced-motion` (feed 166, collage 75), and the restored orientation marker is a walkthrough contract rather than an affordance. **No grounded finding: not applicable.**

### Performance — bounds

This pass added and removed no bound; the fetch ceilings recorded in the earlier critique still stand. **Not applicable.**

### Theo de Raadt — proof class

Compiled is not rendered. Both edited views compile under ERB and the class list is a source fact, but no Rails app booted here: no bundle, no database, no browser. The Wolt band's new width is unproved. **Say so.**

## Selections landed

- **Architect:** `_affiliate_feed_unit.html.erb` now emits `affiliate_feed_unit--brgen` only when `brgen_surface && collage`, and `affiliate_feed_unit--collage` whenever collage applies. The three `layout: :collage` call sites are `marketplace/listings`, `marketplace/deals` (both brgen) and `takeaway/restaurants` (`surface: "takeaway_wolt"`), so only the last changes.
- **QA Engineer:** `test_the_brgen_gallery_class_stays_with_the_brgen_surface` pins the rule, and the stale literal assertion is gone. `ad_visual_contract_test.rb`: 11 runs, 102 assertions, green.
- **Skeptic:** `rails_stack_contract_test.rb` is registered in `known_failures.yml` with `envs: [sandbox]` and its reason. The assertion is correct: this lane's Ruby 3.3.14 is older than the 3.4 RuboCop target, and the project toolchain is 3.4.13.
- **Reliability, in-tree half:** amber's home heading carries `data-visitor-orientation` again, with the comment naming its real consumer, MASTER's human walkthrough check. `test_integrity.rb`: 14 runs, 71 assertions, green.
- **Maintainer:** `RAILS/TODO.md` records both the proved revision and today's reds.

Gates after the repairs:

- `master0: PASS 0 findings; 206 measured, 0 unmeasured, 34 intentional fixtures`
- `master0: INCONCLUSIVE 0 findings; 3421 measured, 422 unmeasured (419 binary, 3 oversized), 0 intentional fixtures`
- `contracts0: 145 file(s), 717 runs, 2 red — rails_stack (registered, sandbox-scoped), repo_hygiene (unregistered)`
- `js0: 113 tests, 113 pass`
- `test0: 1172 runs, 13207 assertions, 1 failure, 0 errors, 0 skips — SWEEP.md at the root`
- `erb0: compiles RAILS/amber/app/views/home/index.html.erb`
- `erb0: compiles RAILS/__shared/app/views/shared/_affiliate_feed_unit.html.erb`

The contract suite was run as `PUB5_SUITE_ENV=sandbox ruby RAILS/test/run_all.rb`, which is how this lane declares its Ruby-version red.

## Declined, with the reason

`repo_hygiene_contract_test.rb` stays red. Its failing assertion is right: `OPENBSD/lib/ruby_select.sh` is operator tooling in a tree that `f1ef8602` defined as `mirror/` plus `data/root.crontab`. Registering it would accept an architecture violation, and moving the file would rewrite what the installed weekly job sources on vm23. Both resolutions belong to an OPENBSD-scope session with host access.

`SWEEP.md` stays where it is. Moving it makes the budget gate green in one line, but it would leave a stale root path in a published council log, which the tree forbids rewriting, and the file's owner is the operator's decision.

Rendered proof of the Wolt band's new width. No browser lane exists here; the change is a source fact with an unproved render.

## Advisory leads, not claimed

1. The weekly host job is broken at `OPENBSD/mirror/usr/local/bin/vps_weekly_integrity.sh:36` and `:46`, attributed to `f1ef8602`. Two candidate repairs: point the script at MASTER-owned libraries and a MASTER-owned health check, or retire the job and its crontab entry.
2. `RAILS/amber/AGENTS.md` still names `OPENBSD/bin/check-rails --profile=contributor` as a golden check; `f1ef8602` deleted that file. Same family as lead 1.
3. `master check`'s verdict is unusable when output is captured: in a redirected run the last `law0: not scanned … binary` line carries no terminator, so the file reads `binarymaster0: INCONCLUSIVE 0 findings; 3421 measured, …`. Observed, cause not established; a MASTER-scope diagnostics question.
4. No Rails app suite, system test or capture ran. The app lanes need a bundle, a database and a browser.
5. `check RAILS` cannot reach PASS: 419 binary and 3 oversized files are unmeasured, the accepted gap recorded in `RAILS/OPERATOR.md`.

## Status

The session's own claims are PASS: each carries the command that produced it. The tree is INCONCLUSIVE. The detector floor is clean for every file it can read, two of the three red contract files are repaired or honestly scoped, and the third is an architecture conflict this tree cannot resolve. Rails runtime behaviour, the Wolt band's rendered width and the weekly host job remain unproved.
