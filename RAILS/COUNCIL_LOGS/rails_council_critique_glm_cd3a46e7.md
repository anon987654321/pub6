# MASTER /fix council critique session — RAILS

Date: 2026-12-18
Main model: GLM (Zhipu) via the z.ai agent runtime — single-model advisory critique; `distinct_models` is 1 and no ballot here is independent deliberation (Council::INDEPENDENCE_GAP applies to this log).
Publication authority: MAIN_PUBLICATION_AUTHORITY admits authenticated GLM (Zhipu) agents to main. Identity is named by the runtime metadata of this session, stated as such — not a cryptographic attestation. Authority chain: the operator's explicit instruction for this session plus an operator-issued PAT used for the authenticated push.
Constitution: v1.6.13 — 1,111 lines, SHA-256 `0cca5d49ec53498ec6db0c911c733692f6c0bf9912b3f9d3cfc749c5e01e5f10`, Git blob `57ed6d96c87aae37db9e43e8628753bb3c5c1bea`. All three measured this session.
Head under review: `cd3a46e7` ("Refine MASTER vision around intelligence and excellence").
Session type: council critique over the RAILS delta `54121ef0..cd3a46e7` (the fix batch landed after the 54121ef0 critique), plus disposition re-verification of `fix_disposition_glm_20261218_full.md`.
Lane: hosted Linux, no Ruby, no Rails bundle, no database, no browser (`which ruby` → nothing). No test, capture or render receipt can be produced here; evidence classes are stated per finding.
Provenance: hand-run critique protocol. The RAILS delta was read as a patch (`git diff 54121ef0..HEAD -- RAILS`, 49 files, +886/−82 excluding new logs), every load-bearing claim was re-verified at its cited line, and one candidate finding was discarded after its disproving evidence was read (Skeptic, below). Prior ledgers read for continuity: `rails_council_critique_glm_54121ef0.md`, `fix_disposition_glm_20261218_full.md`, `rails_council_critique_grok_20261218_session2.md`, `rails_council_critique_91f25a7b.md`.

## Verification observed this session

```text
git rev-parse --short=8 HEAD: cd3a46e7
git diff --stat 54121ef0..HEAD -- RAILS: 49 files changed, 886 insertions(+), 82 deletions(-) (incl. 2 new critique logs)
git ls-files RAILS: 3846 files (app trees __shared+brgen+amber+bsdports+master: 3367)
wc -l MASTER/constitution.yml: 1111
sha256sum MASTER/constitution.yml: 0cca5d49ec53498ec6db0c911c733692f6c0bf9912b3f9d3cfc749c5e01e5f10
git hash-object MASTER/constitution.yml: 57ed6d96c87aae37db9e43e8628753bb3c5c1bea
git log --oneline 54121ef0..HEAD: 30 commits (2 dilla, 1 studio ledger, 12 MASTER typography/council, 8 rails repair, 4 council logs, 3 docs/refinements)
grep -n "def test_" RAILS/brgen/test/services/sso_token_test.rb: 0 (test style is `test "…" do` blocks; file exists, replay/jti covered)
```

Not measured, therefore not claimed: `master check` findings, any test run, any rendered page. All suite receipts cited below are the prior logs' observations, not this session's.

## MASTER and constitution.yml, as analyzed this session

MASTER remains a constitutional repair tool with execution and proof in `bin`/`lib`/`test`. Since 54121ef0, twelve commits changed MASTER itself: the council's typographer charge was strengthened (`272e7131`, `af1afc05`), perceptual review gained letter-density, whitespace and ink-displacement measurement after blind votes (`54a2fb2c`, `054217f1`), five over-threshold methods were split (`1208ac47`), and the relay roster gained the voice it already names (`944c12b1`). None of these touch the RAILS contracts this session reviews.

constitution.yml v1.6.13 (`845ba302`) grew from 1,053 to 1,111 lines and is the same authority-first document: six absolute laws, four-value status vocabulary, clash rulings, method, the /fix loop, principle groups, transformations, craft_sources, elaborations. The v1.6.13 delta adds SUBTRACTION_CHALLENGE, AESTHETIC_CONVERGENCE and SUBTRACTION_FIRST to the method group, folds the editorial lineage into a design group (DOCUMENT_IDENTITY, DOCUMENT_ESSENTIALISM, ZEN_RESTRAINT, TYPOGRAPHIC_TRANSPARENCY, TYPOGRAPHIC_ECONOMY, SPATIAL_DISCIPLINE, STRUCTURE_WITHOUT_ORNAMENT and siblings), extends BRINGHURST to the five levels of typographic review, and adds a /fix-loop gate for consequential typographic redesign. Two observations:

1. The file's own SUBTRACTION_FIRST test caught its author once: the header comment still says "MASTER Constitution v1.6.12" while `version:` says "1.6.13". One-line cosmetic defect, returned to the MASTER owner (this mission owns RAILS only). Same owner note: SUBTRACTION_FIRST's body is one unfolded 230-character line while every neighbour folds at roughly eighty — the file's own MINIMUM_EXPRESSION shape, not a law violation.
2. The constitution still self-applies to this push: MAIN_PUBLICATION_AUTHORITY names GLM (Zhipu) among the families that may publish to main, and the authority chain is the operator instruction plus the operator-issued PAT recorded above.

## Delta review — the fix batch 54121ef0..cd3a46e7

The batch that answered the 54121ef0 critique (`b6df763f` deploy gate, `2de6d391` share_target contract, `dff8f597` money silences, `af1e24bc` whitelists and guards, `7fe66f19` face palette and offline promise, `e02b9aea` palette invariant restore, `2f411164`/`86e8817f` reconciliations) was reviewed as a patch. Overall: the repairs land at their natural owners, name their laws in comments, and come with tests where the lane could author them. Findings below are what survived that review.

### Data Steward (verified at lines)

- `__shared/app/services/shared/stripe_billing.rb:99` — the drop-path log line reads `object[:id].inspect`, but `object` is `event.dig("data", "object")` (`stripe_billing.rb:83`) from `JSON.parse` (`stripe_signature.rb:29`): a string-keyed hash. A symbol key never matches, so the log renders `subscription=nil` on every drop — the one identifier the reconciliation needs is never named. The same method's own `object.fetch("id")` (line 105) and `object["customer"]` (line 108) prove the key class. No test asserts the log content, which is why this survived. **Repaired this session** — `object["id"]`, one character class; evidence class: source inspection of the three call-path files; no runtime receipt.
- The user-missing drop path remains log-only (handle answered true; Stripe will not redeliver): one warn line, no dead-letter row. The prior peer critique asked for the logger, which landed; the dead-letter stays a recorded residual.
- `amber/app/controllers/ai_controller.rb:48-49` — the LLM-output whitelist now guards both enums with `presence_in(Item::MOOD_EFFECTS)` / `presence_in(Item::LIFE_PHASES)`; the constants exist (`amber/app/models/item.rb:127-128`). Off-list strings fall back to the previous value instead of persisting verbatim. Verified sound.

### Maintainer

- `__shared/app/helpers/shared/affiliate_helper.rb:54-56` — the fix commit duplicated its own three-line comment verbatim above the expanded block (lines 57-62 carry the same sentences plus the continuation). **Repaired this session** — first copy removed; prose only, no behavior. MINIMUM_EXPRESSION.
- Dead subtraction done well: `_bundle.sh` lost `add_gem`/`add_gem_group` (no callers), `apps.yml` lost the stale "Only Brgen is admitted to stores" comment and the duplicated planned rows.
- `pub4` residue shrank exactly as the ledger planned: the two free members moved (TOTP issuer now `request.host.presence || "brgen.no"`, `two_factor_auth.rb:19-20`; NodeInfo repository now pub6, `brgen/app/controllers/well_known_controller.rb:57`). The stored-data-coupled members (consent cookie, idempotency prefix, protocol constant) correctly remain named migrations, not renames.
- Cross-owner, returned to MASTER: constitution header comment version mismatch (above).

### Security

- `brgen/app/controllers/posts_controller.rb:31-37` — the unauthenticated `share` action now carries the compensating-control comment: OS share sheet POST (PWA manifest action), staging-only blast radius, publish gated by ShareDraftsController's real-user + verified-email + CSRF requirements. The contract is named where the skip lives; the residual risk is documented rather than hidden. Accepted.
- `bsdports/app/controllers/ports_controller.rb:204-212` — the dead `respond_to?` clause is gone; `nvd_operator?` is now exactly what it verifies (env-configured email match), and the comment records why bsdports keeps no verification columns. The gate's own strength (env email as the sole operator gate) is a standing design choice, unchanged, correctly not silently "fixed".
- `__shared/app/jobs/shared/link_embed_refresh_job.rb:16-19` — arbitrary `constantize` from a job argument is gone: `safe_constantize` plus an `ActiveRecord::Base` subclass check, fail-closed with `ArgumentError`, and the amber test pins it (`amber/test/models/post_link_embed_test.rb:56`). Prior ingress concern closed.
- Still open (carry-over leads, unchanged by this delta, still the top of the auth batch): TOTP codes are never consumed (`two_factor_auth.rb` verifies with drift and records no last-use state — re-verified this session), magic-link tokens stored and looked up as plaintext, sessions without server-side expiry.

### Architect

- Ownership is respected throughout the delta: the typed error belongs to the marketplace engine (`Marketplace::OutOfStockError` raised at `listing.rb:300`, `order.rb:288`, `variant.rb:53`), the whitelists belong to amber's controller, the face tokens belong to MASTER's web layer (`MASTER/lib/master/web.rb:206,218`), and the tests pin each contract from the RAILS/test or app suites. No coupling increase found.
- The substring-refund contract is properly retired: `payment_paid.rb` rescues the typed error instead of matching `"not in stock"` message text, with a comment naming why the old shape was hostage to any rewording. The three raise sites and the rescue now form one owned contract.
- Carry-over residues unchanged: session-cookie flags still have three owners; the Stripe webhook receiver shell is still duplicated amber/brgen; both remain recorded leads from 54121ef0.

### QA Engineer

- The two highest-priority untested surfaces from 54121ef0 now have behavior tests: `brgen/test/services/stripe_billing_test.rb` covers entitlement on create, replay row-idempotence, past_due/deleted stopping entitlement, unknown plan writing nothing, and non-billing events returning false; `brgen/test/services/sso_token_test.rb` covers mint/verify, email normalization, expiry and the nonce-replay path its header says previously failed. Both prior asks closed.
- New ratchet: `test/app_duplication_test.rb` now rejects byte-identical app partials across apps, not just big Ruby copies.
- `test/tv_feed_controller_test.rb` gained the saveData metered-reader assertion matching the controller's existing support (`tv_feed_controller.js:17`); `test/ad_visual_contract_test.rb` pins the collage/brgen-class split that the feed-unit fix changed.
- Gap: no assertion pins the Stripe drop-log content (which is why the nil id shipped); one `assert_match` on the warn line would own it. First dev-host task.
- Still untested, carried: password-reset normalization, server-side session expiry, both webhook controllers at the HTTP boundary.

### Skeptic

- Discarded candidate finding, recorded because a false finding is also evidence: I suspected `plan_found=#{!plan.nil?}` in the drop log was dead code because `ActiveRecord::RecordNotFound` would raise from `Shared::BillingPlan.find` before the guard. Reading the model disproved it: `billing_plan.rb:22` is a plans.yml-backed `all.find { |plan| plan.key == key.to_s }` — Enumerable find returns nil, no raise, the field is reachable, and the "unknown plan writes nothing" test passes. No violation invented.
- The typed-error rescue in `payment_paid.rb` preserves the refund-on-out-of-stock behavior verified end-to-end by `money_reaches_the_right_people_test.rb` (cited observation from the prior ledger; not re-run here).

### Performance

- No new algorithmic concerns in the delta. Bounds remain declared where this session looked: socket timeouts and byte caps in `outbound_http.rb`, per-port transactions in the bsdports importer, the job's `find_each` batching unchanged. The two money-adjacent Float-rounding residues from 54121ef0 (`fees.rb:24`, `s2s_postback_job.rb:53,61`) were not touched by this delta and remain recorded leads, dormant at current volume.

### Accessibility and Typographer

- The 23-`var(--)`/0-defined token finding is closed at the owner: `Master::Web.tokens_block` is injected server-side when the face is served (`web.rb:218`), and `master/test/integration/face_test.rb:24-40` now pins both the injected tokens block and byte-preserved scripts. The test's `expected.b == response.body.b` byte comparison is the right strength for a no-rewriting contract.
- `master/worker.js` offline fallback now covers `/`, `/about`, `/about/nb`, `/preview` (`PAGES`), keeping the promise "/" already kept. Rendered proof still belongs to the capture lane.
- amber remains the fleet's only place where a11y claims are tests (contrast floor, forced reduced-motion). That pattern is still the one to copy.

## Disposition re-verification (spot checks from fix_disposition_glm_20261218_full.md)

| Claimed disposition | Verified this session |
| --- | --- |
| Money silences closed (`dff8f597`) | Yes — drop path logs (`stripe_billing.rb:97-103`, with the id defect repaired this session); typed `OutOfStockError` at three raise sites; behavioral tests landed. |
| Deploy lane gate repaired (`b6df763f`) | Yes — `repo_root` declared `local` before the guard (`_deploy.sh:32-43`); hygiene test resolves both `${_deploy_sh_dir}` forms against their own bases (`repo_hygiene_contract_test.rb:171-186`). |
| share_target contract named (`2de6d391`) | Yes — comment at `posts_controller.rb:31-37`. |
| Face palette named (`7fe66f19`) | Yes — `tokens_block` injection + face test pin. |
| Amber whitelists and guards (`af1e24bc`) | Yes — `ai_controller.rb:48-49` against existing `item.rb:127-128`; `programs_controller.rb:61` now `return unless`. |
| NodeInfo pub6 + TOTP issuer (`2c8f9ec6` batch) | Yes — `well_known_controller.rb:57`, `two_factor_auth.rb:19-20`. |
| SsoToken tests (prior QA ask) | Yes — `brgen/test/services/sso_token_test.rb`, replay path covered. |
| Worker offline promise widened | Yes — `worker.js` PAGES constant. |
| Hairline floor 1x/3x measurement, rendered placeholder band, full `rake test` + `check RAILS` on a dev host | Still deferred to the capture/dev-host lanes — unchanged, honestly recorded. |

## Repairs landed this session

Two mechanical corrections found by this critique, both at their natural owner, both provable by source inspection alone (the lane has no Ruby, so no test receipt exists — stated plainly rather than implied):

1. `stripe_billing.rb:99` — `object[:id]` → `object["id"]`: the drop log now names the subscription instead of always rendering `nil`. Behavior beyond the log line is untouched (the same method already used string keys at lines 105-108).
2. `affiliate_helper.rb` — removed the verbatim-duplicated three-line comment; the expanded block keeps the full rationale.

No other source changes. The critique log is the session's deliverable; the repairs are its supported improvements, with a required test assertion listed below.

## Required actions from this session

1. On a dev host, add the drop-log assertion to `stripe_billing_test.rb` (the warn line contains the subscription id) and run the suite; this session's two repairs need their first boundary receipts.
2. Auth hardening batch unchanged, failing test first: TOTP consumption, magic-link token digests, server-side session expiry.
3. MASTER owner, one line: constitution header comment v1.6.12 → v1.6.13; fold or break the SUBTRACTION_FIRST body line while there.
4. Capture lane: rendered proof of the face's injected tokens block; amber hairline 1x/3x measurement; placeholder-band render.
5. Data steward residual: dead-letter (or ledger row) for the user-missing Stripe sync drop; note the log is the only trace because handle already answered true.

## Status

Overall: PASS for the reviewed delta contracts, disposition claims and re-verifications within the evidence available (line-verified source inspection). INCONCLUSIVE for all suite, render and capture receipts — none can be produced in this lane, and the two repairs above are source-inspection-verified only until the dev-host run. The carry-over auth leads remain open and recorded.
