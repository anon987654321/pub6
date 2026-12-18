# MASTER /fix council critique session — RAILS

- Date: 2026-12-18
- Main model: this session's own LLM (Perplexity Computer), seated as `relay:perplexity`
- Roster: Architect, Security, Skeptic, Maintainer, QA Engineer, Accessibility — advisory personas debated on the single lead model. `distinct_models` is 1. This is not independent deliberation, and no ballot here closes a consequential repair.
- Constitution: v1.6.12, Git blob `9dadd3672ba2cfc10c694fb6c6c8a2a9c8314b09`, governing SHA-256 `945062e5d8c08e44412964dafda509b499ecb9f8aa706eec39d8782ee425d810`, 1053 lines, read in full before work. The SHA-256 was recomputed with `sha256sum` and matches the projection in `MASTER/AGENTS.md`.
- Publication authority: model identity here is not GPT, Claude, Grok or GLM with verified non-free authority, so MAIN_PUBLICATION_AUTHORITY puts this work on a branch and pull request. GitHub refuses branch creation here, so nothing was published; see Publication below.
- Toolchain: no Ruby in this sandbox (`command -v ruby` reports nothing). No detector pass, contract-suite run or Rails app test was possible. Every claim below is source evidence or a reimplementation of a check's own rule, and is labelled as such.

## Gates measured before critique

```text
constitution0: 1053 lines; sha256 945062e5d8c08e44412964dafda509b499ecb9f8aa706eec39d8782ee425d810 matches the AGENTS.md projection
detectors0: not run; no Ruby in this sandbox
contracts0: not run; no Ruby in this sandbox
duplication0: PASS 0 offenders; app_duplication_test rule reimplemented over amber, brgen, bsdports app/**/*.{rb,erb,js,scss}
selection0: 145 contract files selected by run_all.rb; 143 under test/, 2 under plugins/
```

The duplication line reimplements the test's rule, not the test: identical file bytes at the same relative path in two apps, more than twelve lines. It establishes the rule holds over the three app trees at this revision. It does not establish that the suite passes.

## Scope

Rails holds 3,842 tracked files, 2,132 Ruby files and 608 ERB templates. A whole-tree `/fix` here would be five sequential missions, each with its own receipts, and none of them could be verified without Ruby. Claiming one would be a false status, so this session runs the council critique over the tree and confines the repair to a single owner, as `fix.boundaries` requires: RAILS/test, the contract suite every app shares. Other owners were read for dependency evidence only.

Reviewed completely: `MASTER/constitution.yml` (1053), `MASTER/README.md` (66), `RAILS/test/run_all.rb` (439), `RAILS/test/app_duplication_test.rb` (58), `RAILS/test/known_failures.yml` (13), and the sources each seat cites below — `shared/outbound_clicks_controller.rb` (54), `fingerprints_controller.rb`, `concerns/shared/fingerprints_actions.rb` (19), `shared/link_embed_refresh_job.rb` (27), `shared/media_processing_job.rb` (33), `bsdports/app/models/nvd_rate_limit.rb` (59), `bsdports/app/jobs/nvd_cve_crossref_job.rb` (48), `security_advisory_refresh_job.rb`, `nvd_cve.rb`, and the bsdports controllers named below.

Bounded scans, not full reads: 2,132 Ruby files searched for reflective dispatch, unparameterised SQL, CSRF skips, `html_safe` and `raw`; 3,842 files counted and classified. A scan is a lead, not a review.

Unreviewed: every other file in RAILS, including all views, stylesheets, migrations, the brgen engines and the amber product code. No claim is made about them.

## Council critique

### Architect

Ownership holds. I reimplemented the app-duplication rule over amber, brgen and bsdports: no file over twelve lines is byte-identical across apps, so no missed extraction sits behind the shared engine. Shared remains the contract owner; product trees keep their own surfaces. Nothing to change.

### Security

`Shared::OutboundClicksController` skips CSRF deliberately, writes one bounded row behind a 60-per-minute limit and never redirects; `FingerprintsActions` sets a signed, httponly cookie after a strict 64-hex check. One inconsistency: `LinkEmbedRefreshJob` calls `constantize` where `MediaProcessingJob` uses `safe_constantize` and a named error. Its argument comes from `recurring.yml`, not a request, so this is a rename hazard, not injection. No source change.

### Skeptic

Before we commit anything: a stale number in a comment changes no behaviour. I want the Maintainer to say what breaks if 131 stands. If the answer is nothing, this is ceremony, and the constitution tells us to drop ceremony rather than add it.

### Maintainer

`RAILS/test/run_all.rb` states 131 contract files twice, and "sixty-nine files" once. The runner's own globs select 145 today. The count is load-bearing for the argument that one process is risky, so I would not delete it; I would stop pinning an exact number that drifts. Concrete change: say "over a hundred", "the suite", "every contract file".

### QA Engineer

No Ruby here, so no detector pass, no contract suite, no Rails test. The change I can verify is narrow: the diff touches comment lines only, so behaviour is unchanged by construction. Everything else about RAILS runtime remains INCONCLUSIVE, and I will not let this log imply otherwise.

### Accessibility

Not applicable. No template, stylesheet or rendered surface is in this repair's scope, so I have no grounded finding and will not invent one.

## Peer critiques

**Architect to Maintainer.** Agreed, and it is the smallest honest fix: three comment lines, no behaviour. My duplication recomputation points the same way — the tree's real debt is not in this file. Keep the globs untouched; only the prose changes.

**Security to Skeptic.** The Skeptic is right that comments are not behaviour, and wrong that this is therefore ceremony. A comment that misstates the scope of a recursive glob is a safety claim, not decoration. Correcting it costs three lines and removes a false premise. Meanwhile the `constantize` note stays debt, not code.

**Skeptic to Maintainer.** Fair challenge met: what breaks is the next reader's trust. That sentence justifies a recursive glob, and a wrong count invites someone to narrow it "safely". I am not touching behaviour, only a false statement. If you still object, record it; a minority note beats a lie.

**Maintainer to Security.** Security's `constantize` note is the better find and correctly left alone: the name comes from `recurring.yml`, and a loud NameError at the scheduler beats a silent guard. I would only ask that the debt be named here rather than fixed, which it now is.

**QA Engineer to Architect.** Architect's duplication result is a reimplementation, not the test. It matches the rule and the budget, but it is evidence about files, not about the suite passing. Say that plainly, and I will sign the source claim, not the green claim.

**Accessibility to Maintainer.** No objection. Nothing I own is touched: no markup, no focus order, no label. Keep the change to comments and my seat stays honestly empty.

## Disposition

| Finding | Seat | Law | Disposition |
| --- | --- | --- | --- |
| Three stale file counts in `RAILS/test/run_all.rb` comments | Maintainer | TRUTHFUL_STATUS, POLA, MINIMUM_EXPRESSION | Repaired in this commit; comments only |
| `constantize` in `LinkEmbedRefreshJob` where a sibling uses `safe_constantize` | Security | RUBY_API_BOUNDARIES | Recorded as debt; config-sourced name, loud NameError is the correct signal |
| No detector, suite or app test could run | QA Engineer | TRUTHFUL_STATUS, CONSTITUTIONAL_PROOF | Evidence gap, stated; verdict INCONCLUSIVE |
| App duplication across amber, brgen, bsdports | Architect | ONE_OWNER, DRY | Clean by recomputation; no change |

## Verification

```text
diff0: git diff -U0 shows changed lines that are all comments; no code line changed
selection0: 145 = 143 (RAILS/test/**/*_test.rb) + 2 (RAILS/plugins/*/test/**/*_test.rb)
```

The first is the safety proof that matters here: a comment-only diff cannot change behaviour. It is not a test receipt, and no test receipt exists.

## Publication

```text
push0: REFUSED GH013 for refs/heads/rails-council-critique-20261218; repository rule "Disallow branch creation" (ruleset 29833241, include ~ALL, no bypass actors)
```

The intended path was a branch and a pull request. GitHub refused to create the ref for every name, so that path is closed by the repository's own rules, not by choice. The credential in hand can push to main, and that is the one action MAIN_PUBLICATION_AUTHORITY forbids an unidentified model family: publishing this work would mean lending a privileged credential to a PR-only agent. Nothing was published. The two commits exist in the local clone, and the operator can apply or merge them.

## Status

Overall: INCONCLUSIVE for RAILS. PASS for the reviewed comment-truth repair on source evidence. REFUSED for publication, on the authority rule and the ruleset above. No runtime, detector or suite proof was obtainable in this sandbox, and most of the tree was not reviewed. This log and its commit are the deliverable.
