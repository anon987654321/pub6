# MASTER /fix council critique session — RAILS

Date: 2026-12-19
Main model: GLM (Zhipu) via the z.ai agent runtime — single-model advisory critique; `distinct_models` is 1 and no ballot here is independent deliberation (Council::INDEPENDENCE_GAP applies to this log).
Publication authority: MAIN_PUBLICATION_AUTHORITY admits authenticated GLM (Zhipu) agents to main. Identity is named by the runtime metadata of this session, stated as such — not a cryptographic attestation. Authority chain: the operator's explicit instruction for this session plus an operator-issued PAT used for the authenticated push.
Constitution: v1.6.13 — 1,114 lines, SHA-256 `968cb7276bff052d56a84087645e24873c8cd6e06267aec074991a14b80bd213`, Git blob `edc254b5548f6ba8ff29bc3f1c735d3df058165b`. All three measured this session.
Head under review: `9aa7c41e` ("STUDIO: add the canon-checked j_dilla reference take").
Session type: council critique over the RAILS delta `cd3a46e7..9aa7c41e` (51 of the 112 commits touch RAILS), plus disposition re-verification of `rails_council_critique_glm_cd3a46e7.md`.
Lane: hosted Linux. Root apt install is refused here, so Ruby was provisioned user-space from the Debian trixie debs (`ruby3.3` 3.3.14 unpacked to `/tmp/rubydeb/prefix`, run with `LD_LIBRARY_PATH`) — the same 3.3.14 the disposable-lane notes in AGENTS.md measured. No Rails bundle, no database, no browser: no test, capture or render receipt can be produced here; evidence classes are stated per finding. Session text work runs in pure Ruby under RUBY_FIRST; one earlier `sed` pass produced the seed-copy edit and was superseded and re-verified by the Ruby receipt below.
Provenance: hand-run critique protocol. The RAILS delta was read as a patch (`git diff cd3a46e7..9aa7c41e -- RAILS`, 188 files, +3,813/−478 excluding new logs), every load-bearing claim was re-verified at its cited line, and three candidate findings were discarded after their disproving evidence was read (Skeptic, below). Prior ledgers read for continuity: `rails_council_critique_glm_cd3a46e7.md`, `rails_receipt_lane_glm_20261219b.md`, `llm_ergonomics_glm_20261219.md`, `posting_flows_council_20261219004622.md`.

## Verification observed this session

```text
git rev-parse --short=8 9aa7c41e: 9aa7c41e
git rev-parse --short=8 f238c64a: f238c64a (this session's claim commit, pushed before editing)
git log --oneline cd3a46e7..9aa7c41e: 112 commits (51 touch RAILS, 56 touch MASTER; some touch both)
git diff --stat cd3a46e7..9aa7c41e -- RAILS: 188 files changed, 3813 insertions(+), 478 deletions(-)
git ls-files RAILS: 3873 files
wc -l MASTER/constitution.yml: 1114
sha256sum MASTER/constitution.yml: 968cb7276bff052d56a84087645e24873c8cd6e06267aec074991a14b80bd213
git hash-object MASTER/constitution.yml: edc254b5548f6ba8ff29bc3f1c735d3df058165b
sha256sum the three 20261219010501_index_session_age_and_retire_remember_tokens.rb copies: 4b46d256… all equal (byte-identical carriers, the convention test's documented exception)
ruby (deb prefix) 3.3.14 checkout-key codepoints: 73 75 62 73 63 72 69 70 74 69 6f 6e 5f 64 61 74 61 5b 6d 65 74 61 64 61 74 61 5d 5b 23 7b 6e 61 6d 65 7d 5d
ruby (deb prefix) seed copy after: em=0 spaced_en=12 en_total=14 unspaced_en_ranges=2
```

Not measured, therefore not claimed: `master check` findings, any test run, any rendered page. All suite receipts cited below are the prior logs' observations, not this session's.

## MASTER and constitution.yml, as analyzed this session

MASTER remains a constitutional repair tool with execution and proof in `bin`/`lib`/`test`; since `cd3a46e7` 56 commits changed it. The repair-gateway lane grew a free-model pool (kilo keyless gateway `72a37a69`, rate-limit backoff and admission cache `d54af7a4`, retry block parameter `938f7f91`, keyed remote routes only when the operator names the host `bafd8f5b`, keyless relay backends `f78ffb32`), and its first speculative-repair batch machinery (`d6435525`) was rolled back one commit later when the offline batch queue proved broken (`e185dcd8`) — the rollback is recorded in the commit itself, which is the honest shape for a withdrawn mechanism. `/fix` gained sensible defaults and council critique on chitchat (`22f363d4`), the gate now measures what it used to skip (`4a136e3d`, `a5c82e37`), and the command list has one owner (`3b552eac`). The council's discipline hardened: the sweep proposal file was removed and every law's author seated (`4a906d49`), fourteen new seats carry hostile charges (`d38d7b7d`), replies cap at five records (`02203f77`), and the RAILS index gained the tree-claim protocol this session used (`f8890a23`).

constitution.yml is v1.6.13 and changed once, by `63e97c85`: both cosmetic observations from the cd3a46e7 critique are repaired — the header comment admits v1.6.13 (verified at line 1 against `version:` at line 6), the SUBTRACTION_FIRST body is folded to the file's ~80-column shape, and `MASTER/test/test_constitution.rb:38-42` now asserts the header and the version field move together, so the mismatch class cannot recur silently. Two observations this session:

1. The Norwegian em dash law's detector now reads RAILS product templates, not just `*{nb,no}.yml` locale files (`e6ce136c`, with the comment/ERB-blanking fixture in `MASTER/test/test_laws.rb`). It still does not read `.rb` seed and prose sources, which is where brgen's rendered Norwegian copy actually lives (`lib/brgen/bergen_demo_data.rb`, `lib/brgen/plausible_content/*.rb`) — 11 pre-existing em-dash lines in demo data alone. Cross-owner, returned to the MASTER owner (this mission owns RAILS only): teach `norwegian_em_dash` the seed/prose sources, or record them out of the law's scope; this session repaired only the delta-introduced copy (below).
2. The constitution still self-applies to this push: MAIN_PUBLICATION_AUTHORITY names GLM (Zhipu) among the families that may publish to main, and the authority chain is the operator instruction plus the operator-issued PAT recorded above.

## Delta review — the auth batch, the dead-letter, the ownership moves

The batch that answered the cd3a46e7 critique's required actions is the delta's spine: TOTP step consumption plus the ROTP drift-unit fix (`7c8817f0`), magic-link digests at rest (`fd6a659d`), server-side session expiry with a nightly prune (`000ad524`, `25fe580e`), the Stripe dead-letter (`3ce8dec8`, `825e257b`), webhook boundary tests (`122b7784`, `669b6c97`), and the engine taking sole ownership of the auth and social controllers (`8618a47b`). Overall: the repairs land at their natural owners, name their laws in comments, and come with tests where the lane could author them. Findings below are what survived that review.

### Security (verified at lines)

- `two_factor_auth.rb:12-31` — a verified step is consumed in the app's shared cache store under `shared/totp/<user>/step/<n>` with a 5-minute TTL, so an intercepted code replayed from another session fails; `TOTP_DRIFT_SECONDS = 30` replaces the literal `1` that ROTP read as one second of drift, and the comment records the unit error sharply. `brgen/test/controllers/two_factor_test.rb` proves replay across sign-ins redirects to setup, and clears/pins the cache store so markers cannot leak between runs. The prior "TOTP codes are never consumed" lead is closed.
- `user_auth_extensions.rb` — the row keeps only `Digest::SHA256.hexdigest(token)`; the mail carries the raw token; the lookup digests first with a comment naming the owner (`sessions_actions.rb:79-83`). `brgen/test/controllers/magic_link_boundary_test.rb` proves the mailed link signs in, the raw token is nowhere in the row, and the digest alone opens nothing. Prior plaintext lead closed. Pre-existing plaintext rows self-expire inside MAGIC_LINK_DURATION (15 minutes) — bounded, no migration needed.
- `authentication.rb:244-251` — the session dies at read time when `created_at` is older than `Session::MAX_AGE` (30 days), destroying the row and deleting the cookie; `Shared::PruneSessionsJob` batches the same rule nightly at 4:25am (`recurring.yml` in all three apps), and the `20261219010501` migration adds the `created_at` index and retires the remember-token columns. Remember-token callers are gone tree-wide (AccountMerger and UserPurgeJob lines removed; only history files match). Prior "no server-side expiry" lead closed.
- Webhook controllers are exercised at the HTTP boundary with real HMAC signatures: amber's test proves a tampered body answers 401 while two identical signed deliveries land one entitled row (`amber/test/controllers/webhooks/stripe_controller_test.rb`), brgen's proves missing header, wrong secret, timestamp tolerance and valid-after-invalid rejections. The prior "both webhook controllers untested" carry-over is closed.
- The dating identity gate names only a verifier this host actually offers: configured provider → sign-in with the provider named; none → root with `identity_unavailable`, so signing in cannot be offered where it cannot help (`dating/base_controller.rb:20-28`, helpers at 33-40, unknown bypass values open nothing, all pinned in `dating_identity_gate_test.rb` and `federated_identity_contract_test.rb:160-170`).
- Still open (carry-over leads, unchanged by this delta): session-cookie flags with three owners (TODO), substring-matching rescues tree-wide on the `OutOfStockError` precedent (TODO), money-adjacent Float rounding (`fees.rb:24`, `s2s_postback_job.rb:53,61`).

### Data Steward

- The user-missing Stripe drop path is no longer log-only: `stripe_billing.rb:98-107` writes `Shared::BillingSyncDrop` (raw object verbatim, `reason` always one of `user_missing` / `plan_missing` / `user_and_plan_missing` given the guard), the model validates the subscription id, the migration backs it with `null: false` columns and a unique index, and a later event for the same subscription rewrites the row — matching BillingSubscription's own replay rule, named in the model comment. The write failure path logs `drop record failed: <class>: <message>` — said, not silent. Prior required action closed.
- `billing:reconcile[7]` reports drift read-only: pagination at 100 with a cursor-stall guard (BOUNDED_OPERATIONS), subscription-id regex before any URL is built, abort with a non-zero exit when drift exists. Both the paging and the drift classification are tested against a stubbed provider (`brgen/test/services/stripe_billing_test.rb:33-51`).
- The dead-letter table exists in amber and brgen only — the same footprint as BillingSubscription; bsdports carries no billing. The two `20261218120000_create_billing_sync_drops.rb` carriers are byte-identical (SHA `7da52e38…`), inside the migration-convention test's documented same-content exception.

### Architect

- The engine now owns the auth and social controllers outright: sessions, passwords, sso, reactions and outbound clicks moved to `__shared/app/controllers/` as thin `::ApplicationController` subclasses over the shared concerns, `Session` moved to `__shared/app/models/session.rb`, 18 per-app copies deleted. `shared_wiring_check_test.rb` inverts its old shape: instead of pinning shims it forbids an app copy that would shadow the engine through Zeitwerk, and the coverage tests read sso from `__shared`. The commit records its own limit honestly — apps were not booted in that lane, so Zeitwerk loading is proved by precedent (the engine already served top-level controllers and models).
- Migration convention is now written where migrations live (`engine.rb:34-40`: date plus UTC HH:MM, check `ls <app>/db/migrate | tail`) and enforced by `engine_migration_convention_test.rb`: no new engine migrations (the three historical ones listed), no declared-but-unread migration path, commerce-ledger carried byte-identical by both consumers, cross-app stamp uniqueness with the eight historical collisions named as history.
- `Brgen::CommunityTwinMerge` folds seed-twin communities conservatively: slug aliases and same-name groups merge only when seed provenance (operator seed account) is proven, memberships/bans/wiki pages dedupe rather than duplicate, attachments purge, the counter cache reads back from the table instead of trusting arithmetic, and the migration's `down` records that a merge is not invertible because the folded rows were seeds. Three tests pin alias fold, oldest-wins collapse, and the leave-alone rule for a real community that shares a seeded name.
- `LinkEmbedRefreshJob` accepts only `"Post"` now — a literal allowlist, fail-closed with `ArgumentError`, amber's test extended to `"User"`. Residual, recorded: a bare `Post` constant would NameError in an app without that model if one were ever scheduled; bsdports has no Post and schedules no embed refresh, so the coupling is dormant. One line for the next dev-host batch.

### QA Engineer

- The delta's new behavior tests cover the boundaries that were carried as gaps: magic-link roundtrip, session CSRF boundary, TOTP replay and drift units, webhook signatures in two apps, reconciliation paging and drift, dead-letter writes, normalized password resets in three apps from one shared module (`__shared/test/password_reset_requests.rb`, identical flash and redirect for unknown addresses — no membership disclosure), marketplace listing drafts and variants, bsdports comment kinds (85 lines), the twin merge, the editorial seed, and the draft-chip unit test that keeps CSRF tokens and password fields out of snapshots.
- Receipt hygiene improved at the harness level: a failed page assertion prints a digest under a kilobyte instead of the page (`assert_page_digest_contract_test.rb` exercises the shipped helper), SimpleCov's template-compile warnings go to a log beside the report instead of the receipt (`__shared/test/coverage.rb:87-101`), and `with_env` is one shared module instead of per-file copies.
- `run_apps.rb` turns inherited-red archaeology into a diff: each app's full suite runs at session granularity against `known_app_failures.yml`, where an unregistered red and a stale row are the same refusal. The ledger starts empty and grows only with a receipt behind it — honest by construction.
- Gap: nothing pins the checkout form's nested metadata keys (the near-miss in Skeptic, below, is exactly the class an assertion would own: stub the POST and assert `subscription_data[metadata][plan]` and `[user_id]` are sent). First dev-host task.
- `analysis_status_label_test.rb` lost its skip scaffolding because amber's test environment now connects the queue database (`config/environments/test.rb:5-8`, `solid_queue.connects_to`), so the heartbeat tests run against real Solid Queue models instead of skipping. The removal is justified by the config change, not wishful.

### Skeptic

- Discarded candidate finding, recorded because a false finding is also evidence: this session believed `subscription_checkout_url` sent subscription metadata under a mangled key `subscription_dataetadata][` — a money-path defect that would have been the lead finding. Two shell displays agreed on the mangled form. A pure-Ruby character-ordinal receipt disproved it: the file's key literal is `subscription_data[metadata][#{name}]` (codepoints `…64 61 74 61 5b 6d 65 74 61 64 61 74 61 5d 5b…`, `[m` present). The phantom was this session's own instrument: the chat pipeline strips ANSI-SGR fragments from displayed text, and the literal `[m` inside the correct key was eaten exactly where `[m` is the SGR reset body. The Read tool and the codepoints agree; the greps were corrupted displays of an intact file. Nothing was repaired because nothing was broken — the verification script refused the unrecognized shape and printed the receipt instead of guessing. Every displayed literal containing `[m` from this lane should be read with the same suspicion.
- Discarded candidate: suspected the dead-letter's `find_or_initialize_by` + `update!` could collide with its own unique index under concurrent events. The row is found-then-updated by the same key, so the write path cannot create a duplicate; a failed write lands in the logged rescue and the warn line remains the floor. No violation invented.
- Cross-checked the face probe's asset-version digest against its owner: `RAILS/master/probe.rb` hashes offline body, particles.js, speech.js, font, manifest, icon, then the worker template — the same order `MASTER/lib/master/web.rb:233-238` uses. Faithful mirror; a real order mismatch would fail loudly on the dev host, not silently.

### Performance

- No new algorithmic concerns in the delta. Bounds are declared where this session looked: the reconcile task's 100-per-page loop with the cursor-stall raise, the prune job's `in_batches.delete_all`, the twin merge's `find_each` with an `includes(:user)` preload. The two Float-rounding residues from 54121ef0 were not touched by this delta and remain recorded leads.

### Maintainer

- The critique-log index carried its last two rows twice, byte-identical. **Repaired this session** in the claim commit `f238c64a` (rows deduplicated, claim line added per protocol).
- The env-check wrappers are consistent in shape (`bin/env-check` → the shared `MASTER/tools/lane/env_check.sh <app>`); `f07c692d` added `set -euo pipefail`, amber places it before the comment and brgen after — zero behavioral difference, noted for consistency only, not repaired (comment placement churn is not a supported improvement).
- Cross-owner, returned to MASTER: the em-dash detector's seed/prose blind spot (observation 1 above); nothing else crossed the boundary this session.

### Accessibility and Typographer

- **Repaired this session**: the delta introduced eleven lines of Norwegian rendered copy with spaced em dashes (`lib/brgen/bergen_demo_editorial_posts.rb` — post titles, bodies and threaded comments the seeder stores and the feed renders). DASHES names the spaced en dash for Norwegian asides; the sweep commits (`3922c5fb`) and the detector both miss `.rb` seed sources, which is how they landed. All 12 spaced em dashes (11 lines; one line carries two) are now spaced en dashes, verified in pure Ruby: `em=0 spaced_en=12 en_total=14 unspaced_en_ranges=2` — the two unspaced ranges ("Byparken–Nesttun") are the law's range form and were left alone. Evidence class: source inspection; seed content, re-runnable, no stored-data coupling. The first edit was made with `sed` before RUBY_FIRST was applied to this session's own tooling; the Ruby pass reproduces the same file byte-for-byte and its receipt stands for both.
- The dash sweep that did land is verified: locale files and rendered view strings carry no em dashes (remaining em dashes are ERB/Ruby comments and English copy, which DASHES does not govern), the billing period separator and `document_title` joiner are spaced en dashes pinned by `community_page_test.rb` and `users_profile_test.rb`, and the detector now reads template copy rather than template comments (`e6ce136c`, fixture-covered).
- The posting-flows council's asks landed intact: kind-first comment entry on bsdports (fieldset + visually hidden legend + radio chips + `aria-live` hint switching, both locales, controller permits `:kind`, model validates inclusion, 85-line test), preset captions naming the film stock under each style, the erasure guarantee visible at capture time (pinned in `amber_erasure_contract_test.rb` against both locales), and the draft-resume chip with a visible one-click discard and `role="status"`.
- amber's masthead dropped from a fixed 72svh to `clamp(15rem, 40svh, 27rem)` with the second (editorial) block's stale `min-height` removed, and brgen's navigation is mobile-only at every width by recorded operator decision, with the md+ clearances and their rationale comments removed together — dead conditional CSS would have been the alternative. Rendered proof for all of the above belongs to the capture lane: no browser here, so visual receipt is INCONCLUSIVE by lane, stated plainly.

## Disposition re-verification (the cd3a46e7 session's required actions)

| Required action from cd3a46e7 | Verified this session |
| --- | --- |
| 1. Drop-log assertion in stripe_billing_test.rb | Yes — `brgen/test/services/stripe_billing_test.rb:80-103` asserts the live warn line names subscription, user_id, plan and both found flags. |
| 2. Auth hardening batch, failing test first (TOTP consumption, magic-link digests, server-side session expiry) | Yes — all three landed `7c8817f0`, `fd6a659d`, `000ad524`/`25fe580e` with boundary tests (two_factor_test, magic_link_boundary_test, session_boundaries_test); the ROTP drift-unit bug fixed alongside and named. |
| 3. MASTER owner: constitution header v1.6.13 + SUBTRACTION_FIRST fold | Yes — `63e97c85` plus `test_constitution.rb:38-42` pinning header equals version field. |
| 4. Capture-lane rendered proof (face tokens block, hairline measurement, placeholder band) | Still deferred to the capture lane — unchanged, honestly recorded. |
| 5. Dead-letter (or ledger row) for the user-missing Stripe sync drop | Yes — `Shared::BillingSyncDrop` with raw-object replay, verified above. |

## Repairs landed this session

Two mechanical corrections, both at their natural owner, both provable by source inspection (the lane has no Rails, so no test receipt exists — stated rather than implied):

1. `lib/brgen/bergen_demo_editorial_posts.rb` — 12 spaced em dashes → spaced en dashes in Norwegian seed copy (DASHES); ranges untouched; Ruby-verified (`em=0 spaced_en=12 … unspaced_en_ranges=2`).
2. `COUNCIL_LOGS/INDEX.md` — the byte-identical duplicate rows removed (claim commit `f238c64a`, which also carried this session's tree claim per `f8890a23`'s protocol; the claim clears with this landing).

The checkout-metadata investigation landed no change because the file was already correct — the near-miss is recorded in Skeptic as the instrument lesson it is.

## Required actions from this session

1. On a dev host, assert the checkout form's nested metadata keys (stub the POST, assert `subscription_data[metadata][plan]` and `[user_id]`) and run the suites; this session's dash repair and the index dedup need their first boundary receipts.
2. MASTER owner: teach `norwegian_em_dash` the `.rb` seed/prose sources (bergen_demo_data.rb, plausible_content/*) or name them out of the law's scope, then sweep the standing em dashes in brgen's seed corpus.
3. Unchanged carry-overs, failing test first: session-cookie flags to one owner, substring-rescue retirement on the OutOfStockError precedent, integer minor units for money (`fees.rb:24`, `s2s_postback_job.rb:53,61`).
4. Capture lane: rendered proof of the draft chip, the kind hints, the preset captions and the amber masthead clamp.
5. Data steward residual, unchanged: the dead-letter row is the only trace because the webhook already answered true; the reconcile task is the tripwire, schedule it where the operator wants it.

## Status

Overall: PASS for the reviewed delta contracts, disposition claims and re-verifications within the evidence available (line-verified source inspection). INCONCLUSIVE for all suite, render and capture receipts — none can be produced in this lane, and the dash repair is source-verified only until the dev-host run. The carry-over leads remain open and recorded. One near-miss finding was discarded on codepoint evidence; the log records it so the next session inherits the instrument lesson, not the phantom.
