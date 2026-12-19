# MASTER /fix required actions landing — RAILS

Date: 2026-12-19
Session: `rails_fix_landing_glm_1520a80b` — claimed at `2965b8cd` before editing, per the index protocol; this landing clears the claim.
Base under review: `1520a80b` (the critique session's own landing; the tree under `1520a80b` also carries the relay-seat batches `12f31ac0`–`a3a2c46f`).
Mission: land the five required actions of `rails_council_critique_glm_9aa7c41e.md` and the residuals its seats recorded, plus the three open carry-over checkboxes in `TODO.md`.
Lane: hosted Linux. Ruby 3.3.14 unpacked user-space from the Debian trixie debs (`ruby3.3` + `libruby3.3`, plus `ruby-minitest` 5.25.4 and `rubygems-integration` via `dpkg -x`, run with `LD_LIBRARY_PATH` and `MT_NO_PLUGINS`) — this lane ran the MASTER minitest suite and `master check` for real. Still no Rails bundle, no database, no browser: RAILS behavior tests are authored, not run; evidence classes are stated per change.

## Receipts

```text
master check (MASTER tree): PASS 0 findings; 231 measured, 0 unmeasured, 34 intentional fixtures
master check RAILS: PASS 0 findings; 3878 measured (421 at binary level, 1 by declared allowance), 0 unmeasured
MASTER suite before/after: identical failure and error counts across 73 suite files (the lane's browser/host reds are unchanged and unattributed); test_laws 27→28 runs with the new detector test, 0 failures
test_laws.rb: 28 runs, 354 assertions, 0 failures, 0 errors, 0 skips
test_constitution.rb: 41 runs, 1259 assertions, 0 failures, 0 errors, 0 skips
em dash sweep: em codepoints 114→42 (all 42 comment-resident, lawful), en 16→88, finding lines 72→0, 10 files changed, 72 line pairs, ranges untouched
decimal_price exactness: 7 cases (1299→"12.99", 1450→"14.50", 0→"0.00", 5→"0.05", 51_234_567→"512345.67", -8450→"-84.50", 100→"1.00")
whole-dollar rounding: integer (cents+50)/100 equals Float round on 16 census cases including negatives
```

`master check RAILS` PASS is a first for this tree at this revision: the 9aa7c41e lane recorded check findings as "not measured, therefore not claimed". One pre-existing review finding fell out of the first real run (`community_twin_merge.rb:66`, 26 body lines against the 25 review threshold). This session drafted its own fold extraction for it; openhands' `relocate` helper (`d723e636`) landed the same repair on main while the session worked, so at the rebase onto `6aecc143` the redundant draft was skipped and the finding is dispositioned repaired at the rebase head rather than carried.

## What landed

1. **The em-dash law reads the brgen seed corpus** (9aa7c41e required action 2). `norwegian_em_dash` now applies to `*.rb` under `RAILS/brgen/lib/brgen/` through a Ripper copy extractor in `MASTER/lib/master/detectors.rb`: string literal contents are the copy, comments and code are blanked with line numbers kept, word lists and heredocs lex as string content, and a source that cannot lex is reported for review instead of skipped silently. Mirror-fixture test added to `test_laws.rb`. The corpus is read as a unit and no language is detected: the English pools are copy too, and the sweep keeps them lawful with the Norwegian ones.
2. **The seed corpus sweep** (same action). 72 em dashes in 72 literal lines across 10 files became spaced en dashes; comment dashes (42 codepoints) are lawful and untouched; the 16 en-dash ranges were left alone. Files: affiliate_placeholders, bergen_demo_data, bergen_demo_posts, bergen_demo_seeder, city_content, per_city_seeder, plausible_content, plausible_content/commerce, plausible_content/prose, takeaway_seed. Evidence class: Ruby receipt above, re-runnable; the detector over the real corpus reports 0 before→after findings.
3. **The checkout metadata keys assertion** (required action 1, the QA gap). `brgen/test/services/stripe_billing_test.rb` stubs the POST and asserts the checkout form sends `subscription_data[metadata][plan]` and `[user_id]` plus mode and price — the class the Skeptic near-miss showed no assertion owned. Authored, not run.
4. **One session policy owner** (required action 3, Security carry-over; TODO checkbox). `Shared::SessionPolicy` (`__shared/lib/shared/session_policy.rb`, required from `rails-shared.rb`) owns the identity-cookie flag shape as a method computed on call (the module loads before the environment settles, so a load-time constant could freeze the wrong production answer) and re-exports `MAX_AGE`; `Session::MAX_AGE` delegates, so the read-time expiry and the nightly prune read one value; rotation stays with `start_new_session_for`/`terminate_session`, named in the policy header. Three writers now read it: the store initializer, the signed `session_id` cookie and the `browser_fingerprint` marker. Behavior delta, stated: the fingerprint cookie gains `domain: :all` and the production-only Secure flag — apex-scoped like the identity cookies it belongs to, matching "one identity across a city's verticals"; the dating splash's `STARTED_COOKIE` stays host-only on purpose (a funnel marker, not an identity cookie) and is named out of the policy's scope. Contract test added to `cross_subdomain_session_test`: three writers, one shape, parsed from Set-Cookie.
5. **The typed payout held error** (required action 3, substring-rescue retirement on the OutOfStockError precedent; TODO checkbox). The tree-wide census found exactly one substring-matching rescue outside tests: `payouts_controller.rb` classifying the held guard by `error.message.include?("held")`. It now rescues `Marketplace::PayoutHeldError` (new engine error class, `ArgumentError` subclass, comment naming the contract); `Payout#release!` raises it; the bare `ArgumentError` fallback answers `payout_not_pending`. `payout_test.rb` pins the typed raise and the bare-ArgumentError path. Authored, not run.
6. **Integer minor units** (required action 3; TODO checkbox). `fees.rb` was already integer arithmetic — `dff8f597` repaired it before the 9aa7c41e critique ran, so the carried citation was stale; verified by source and recorded rather than re-changed. `s2s_postback_job.rb:53,61` were real: the MediaGo price now composes the exact decimal string from integer minor units (`decimal_price`, verified against the old Float output on census cases — value-identical, cleaner wire form) and the Revcontent whole-dollar rounds by `(cents + 50) / 100` with no Float on the path; both wire values stay pinned by `s2s_postback_job_test`. Remaining `/ 100.0` sites in the tree (`money_in_ore.rb:24`, outfit/item/sustainability estimates) are display and estimation conversions, not money movement; recorded, not churned.
7. **The LinkEmbedRefreshJob residual** (Architect, "one line for the next dev-host batch"). The model resolves by name through `safe_constantize` and fails closed with the same `ArgumentError` in an app without the model; amber's four-name rejection test exercises both branches of the new guard.
8. **The twin-merge BOUNDED_LOAD disposition** (the review finding above). The session's draft folded the three move-or-destroy blocks of `merge_into!` through one helper (`fold_rows!`) on the original base; openhands landed the same repair first on main as `relocate` (`d723e636`: same exists-then-destroy, else-update shape, same unique keys, five merge tests 13 assertions 0 failures, rubocop clean, detectors 0 findings). At the rebase the redundant draft was skipped and upstream's helper stands; equivalence verified by source inspection, not by re-running this lane.

## Required actions disposition

| Required action from 9aa7c41e | Disposition this session |
| --- | --- |
| 1. Checkout metadata keys assertion; first boundary receipts for the dash repair and index dedup | Test authored (3). The dash repair now has its boundary receipt: `master check RAILS` reads the swept corpus through the new detector and reports 0 findings. Index dedup verified by source at the claim commit. RAILS suites remain dev-host work. |
| 2. Teach `norwegian_em_dash` the seed/prose sources, then sweep the corpus | Landed with receipts (1, 2), including the MASTER test fixture. |
| 3. Session-cookie flags to one owner; substring-rescue retirement; integer minor units | All three landed (4, 5, 6); fees.rb verified already-landed rather than re-changed. |
| 4. Capture lane: rendered proof of the draft chip, kind hints, preset captions, masthead clamp | Still lane-blocked: no browser here. Unchanged, honestly recorded. |
| 5. Schedule the reconcile tripwire where the operator wants it | Left operator-gated on purpose: the task's own header records "it answers keep or kill when that is being decided, not continuously", and the operator has not named a cadence; scheduling it nightly would contradict the recorded intent and add paid-API traffic. |

## Bounds

- No Rails lane: every RAILS behavior test this session authored is unrun; the session-policy, payout and s2s changes rest on authored tests plus source inspection, and each names its test file.
- Rebase onto `6aecc143`: the landing replayed over openhands' seed restructure (`8b9e3c0e`, `d723e636`, `8d5f8460`) and the owner's amber batch (`6aecc143`). The dash sweep followed the moved copy: the nine relocated `bergen_demo_data` literal lines and the extracted `BergenDemoVerticalListings` listing (one literal dash) re-swept at their new homes, comment dashes untouched. The rebase lane is a fresh sandbox with no Ruby, so the receipts above are the landing run's originals, and the rebase head's corpus census is a static read: 0 string-literal em dashes, 42 comment-resident dashes.
- The detector's corpus boundary is `RAILS/brgen/lib/brgen/**/*.rb`: amber and bsdports carry zero `.rb` files with em dashes (census receipt), and seed copy elsewhere stays with the locale/template laws.
- The MASTER suite's browser, host and gem reds pre-date this session; the before/after counts are identical and nothing is attributed or repaired here.
- The dead-letter reconcile tripwire stays a read surface, per its own header comment, until the operator names a cadence.

## Status

Overall: PASS for the landed contracts within the evidence available (Ruby receipts, `master check` PASS on both trees, MASTER suite green where the lane can run it). INCONCLUSIVE for every authored-but-unrun RAILS test — stated per change, not implied. The two lane-blocked required actions (capture proof, reconcile cadence) remain recorded and are the next session's unchanged leads.
