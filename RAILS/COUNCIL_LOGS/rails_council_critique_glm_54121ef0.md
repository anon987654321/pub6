# MASTER /fix council critique — RAILS (deploy lane, identity gates, money, motion)

- Mission: hand-run critique protocol under the constitution. No MASTER mission id; this session did not run `bin/master fix` — the lane has no Ruby, no Rails bundle, no database and no zsh, so no repair or test could be proven at its boundary. No relay seat was opened and no MASTER receipt was written. See Provenance.
- Date: 2026-12-18
- Main model: GLM (Zhipu) via the z.ai agent runtime — single-model advisory critique, not independent deliberation. `distinct_models` is 1. Every seat's words below were written by this one model and are not evidence of agreement between weights. No ballot here closes a consequential repair (Council::INDEPENDENCE_GAP applies to this log exactly as it does to a mission).
- Publication authority: MAIN_PUBLICATION_AUTHORITY admits authenticated GLM (Zhipu) agents to main. Identity: GLM, named by the runtime metadata of the session that produced every reply below — not a cryptographic attestation, and stated as such. Authority: the operator's explicit instruction for this session plus an operator-issued PAT used for the authenticated push. The authenticated push itself is the recorded integration event.
- Constitution: v1.6.12 — 1,053 lines, SHA-256 `945062e5d8c08e44412964dafda509b499ecb9f8aa706eec39d8782ee425d810`, Git blob `9dadd3672ba2cfc10c694fb6c6c8a2a9c8314b09`. All three re-measured this session; blob and digest match the entry projection in `MASTER/CLAUDE.md:13` exactly, so the projection is current and this session is governed by it.
- Head under review: `54121ef0` (`sweep: the radical-simplification proposal, measured`).
- Prior ledgers read for continuity: `rails_council_critique_e43854fc.md` (GLM, affiliate stack), `rails_council_critique_openhands_20261218.md` (relay admission failure + gate measurements), `rails_council_critique_20261218.md` (particle surfaces), `rails_full_roster_e15dbef8.md`, `rails_field_state_a9d4d51c.md`. This session attacks areas none of them covered: the deploy shell, auth/identity gates, money sync, and the master face's stylesheet contract.
- Provenance: the critique ran by hand. Four read-only surveys fanned out over the tree (shared engine, brgen, amber+bsdports+master, ops shell and test infra), then every load-bearing finding was re-verified at its cited line by the lead model before admission; the spot-checks all matched. What is recorded below is what was actually read and measured.
- Verdict: advisory critique complete. No source changes landed this session — with no test runner in the lane, a change could not be proven at its boundary (TRUTHFUL_STATUS), so findings are recorded as concrete leads with their evidence classes. Overall status: INCONCLUSIVE (source evidence only).

## Verification observed this session

Commands and outputs actually produced here (no Ruby, Node or zsh in the lane; all measurements are git, grep and digest commands):

```text
git rev-parse HEAD: 54121ef08d4a67e6321e3fc9139001ad86ec2a1e
wc -l MASTER/constitution.yml: 1053
sha256sum MASTER/constitution.yml: 945062e5d8c08e44412964dafda509b499ecb9f8aa706eec39d8782ee425d810
git hash-object MASTER/constitution.yml: 9dadd3672ba2cfc10c694fb6c6c8a2a9c8314b09
git ls-files RAILS: 3838 files (brgen 1868, amber 574, bsdports 230, master 26, __shared 668)
git ls-files RAILS/test: 413; app-embedded suites: 660
grep -c "var(--" RAILS/master/index.html: 23; grep -cE "^\s*--[a-z-]+:" same file: 0
grep -rn "SRC_DIR" RAILS/*.sh: one occurrence, undefined
ls OPENBSD: README.md TODO.md data mirror (no lib/)
grep -rc "pub4" RAILS/__shared/app + RAILS/brgen/app: 20 sites
```

Not measured this session, therefore not claimed: `master check` findings, any test run, any rendered page. The most recent recorded gate receipts are in `rails_council_critique_openhands_20261218.md`: `check MASTER` PASS 0 findings across 205 measured files; `check RAILS` INCONCLUSIVE 0 findings across 3,412 measured files (422 unmeasured: 419 binary, 3 oversized); MASTER suite 1,171 runs / 13,206 assertions / 0 failures. Those are cited observations, not this session's.

## MASTER and constitution.yml, as analyzed this session

MASTER is a constitutional repair tool, not a policy document with a CLI. `bin/master fix` runs scoped missions: it refuses on the production host (`fix.rb:201`), resolves scope into per-tree missions (`mission_scopes`, `fix.rb:316-334`), measures a detector and architecture baseline, then loops owner-chunked repair passes (`repair_scopes` caps a write batch at 16 files, `fix.rb:36`). Every pass closes with critiques, not only the final verdict (`critique_pass`, `fix.rb:1161-1167`): a council ballot over the actual `git diff HEAD` bytes (`Council.review_patch`, `council.rb:394-425`), perceptual review over touched surfaces, and detector rescan. Convergence means a repeated measured state; plateau requires an unchanged cosmetic finish before PASS (`fix.rb:372-378` in the constitution, mirrored in code). The council protocol itself is two-phase — independent first observations, then a round where each seat sees the others (`Council.reciprocal`, `council.rb:217-226`), with ballots KEEP/REJECT/INCONCLUSIVE and a shortlist rule of two KEEP and no REJECT (`council.rb:369-375`). One model may sit in every chair and its objections count, but its approval is explicitly not independence (`council.rb:404-405`) — which is why this log is advisory.

constitution.yml v1.6.12 is organized as authority first: six absolute laws (PRESERVE_FIRST through REFUSE_RATHER_THAN_INVENT), a four-value status vocabulary, named clash rulings, then method, the /fix loop, and principle groups (robustness, code, prose, typography, design, usability, accessibility) closed by transformations, craft_sources and elaborations. Three observations from this session's reading:

1. The constitution is self-applying to this very push. MAIN_PUBLICATION_AUTHORITY names GLM (Zhipu) among the families that may publish to main, and its enforcement clause admits repository instructions govern cooperating agents — the operator instruction plus PAT is the authority chain recorded above. The same law's demand for trusted-runtime identity is why the header states the identity evidence plainly instead of claiming verification it does not have.
2. The /fix loop's write boundaries (`fix.boundaries`: one mission owns one product tree; RAILS batches stay within one app or shared owner) are what keep a critique like this honest about scope: cross-owner defects are returned to their owner, not repaired in passing.
3. The tree largely enforces the constitution mechanically — `RAILS/test/` holds 413 contract, ratchet and lint tests that pin laws as tests (duplication budgets, write-throttle naming, red ledger, secrets tracking). The failures found below are concentrated where no test owns the invariant yet.

## Council critique

### Architect

The engine boundary is still the tree's best decision: hard rules live once in `__shared` (SSRF transport, billing plans, ledger, identity), hosts stay thin, and `RAILS/test/app_duplication_test.rb` budgets byte-level copies instead of pretending none exist. The residue is drift the byte-budget cannot see:

- The session-cookie invariant has three owners: `__shared/config/initializers/session_store.rb:18-23`, `__shared/app/controllers/concerns/shared/authentication.rb:112-115` (whose comment admits "secure: mirrors that initializer"), and `terminate_session` at `authentication.rb:127-129` ("same domain as it was written with"). One edit without the other two silently breaks cross-vertical sign-out. ONE_OWNER: the cookie flags need one named constant.
- The Stripe webhook receiver shell is duplicated between `amber/app/controllers/webhooks/stripe_controller.rb:18-31` and `brgen/app/controllers/webhooks/stripe_controller.rb:26-39` (same forgery skip, throttle limit, verify→handle→rescue ladder), and it is invisible to the ratchet because the copies are not byte-identical. The engine already owns `Shared::StripeBilling` and `Shared::StripeSignature`; the controller shell is the un-extracted half.
- `brgen/config/routes.rb` declares the conversation route tree twice (main host 220-236, messenger subdomain 288-295) with the two blocks already differing in allowed actions — seven sub-resources copy-maintained.
- The payment pipeline reaches into engine classes through `defined?(Marketplace::Order)` soft references (`brgen/app/services/webhooks/payment_paid.rb:12,16,61,67,71,111`): a rename compiles fine and just stops paying. Name the payable classes at one owner instead.
- `AccountMerger` is the only shared service outside the `Shared::` namespace (`__shared/app/services/account_merger.rb:10` against ~60 siblings). Possibly deliberate for host-model routing; if so, say so where the class is defined.

### Security

The strongest surfaces held up to re-reading: `Shared::OutboundHttp` (resolve-once, pin-the-socket, fail-closed on mixed DNS, 44 tests plus a lexical lint), the Vipps HMAC chain (`brgen/app/controllers/webhooks/vipps_controller.rb:57-94`, timestamp + body hash + constant-time compare, fail-closed on blank secret), and the fail-closed tenant bootstrap (`brgen/app/controllers/application_controller.rb:108-114`). The residue, each verified at its line:

- Password reset skips the normalization every other lookup applies: `__shared/app/controllers/concerns/shared/passwords_actions.rb:29` looks up `params[:email_address]` raw, while `sessions_actions.rb:48` strips and downcases. Stored emails are downcased on assignment (Rails `normalizes`), which does not apply to query values, so mixed-case reset input silently does nothing while the response still says "sent". Fails closed, but dead for those users.
- TOTP codes are never consumed: `__shared/app/controllers/concerns/shared/two_factor_auth.rb:14` verifies with drift and records no last-used step anywhere; a captured code replays within the drift window and re-arms the one-hour `two_factor_verified_at` window (`two_factor_auth.rb:25`). The 10-per-10-minutes throttle bounds brute force, not replay.
- Magic-link tokens are stored and looked up as plaintext: `__shared/app/models/concerns/shared/user_auth_extensions.rb:44-47` writes the raw token; `sessions_actions.rb:81` finds the user by it. Referral tokens are hashed (`brgen/app/controllers/referral_splinters_controller.rb:52-56`) — the asymmetric treatment of an auth token versus a marketing token reads as an oversight.
- Sessions never expire server-side and the cookie is permanent (`authentication.rb:112-115`; the `Session` models carry no expiry; no retention job exists). Password change and "sign out other sessions" destroy sessions, so the mitigations are user-initiated only.
- `bsdports/app/controllers/ports_controller.rb:211`: `verified = !Current.user.respond_to?(:email_verified?) || Current.user.email_verified?`. bsdports' `User` includes no `Shared::EmailVerification` (verified this session), so `respond_to?` is always false and the operator gate reduces to an email string match. Worse, the concern itself fails open (`email_verification.rb:17-20`, `return true unless has_attribute?(:email_verified_at)`).
- `brgen/app/controllers/posts_controller.rb:31` skips CSRF verification on the authenticated `share` action (lines 135-163 verified: creates a `ShareDraft` and stages attacker-supplied multipart media under the signed-in visitor's session). No compensating origin check exists and — unusually for this tree — no comment explains the skip. Hypothesis, unlabeled: it is the Web Share Target entry point, where no token is available; an origin check would close it while keeping the contract.
- `Shared::SsoToken` (cross-app mint/verify/nonce-replay, `sso_token.rb:63-125`) has no test anywhere in either test tree — the highest-value untested code in the engine.

### Skeptic

Suspicions this session cleared, recorded because a false finding is also evidence: the sold-out refund path is exercised end-to-end by `brgen/test/services/money_reaches_the_right_people_test.rb`; the whitelist in `app_duplication_test.rb` matches reality (no byte-identical non-trivial copies beyond the budgeted set were found); `master/README.md` looked like a stub but is the full release contract. What stays hypothesis, labeled as such: the `_deploy.sh` `print -P` format-string question needs a zsh box; the DM conversation race (`brgen/engines/messenger/app/models/conversation.rb:112-115`, no pair-level uniqueness constraint) has a verified structure but an unproven hit; the `payment_paid.rb:87-88` refund branch keys on the substring `"not in stock"` raised from three files — the fragility is real, the blast radius is bounded by the webhook's retry. And the standing honesty note: 419 binary files, including the vendored `maplibre-gl.js`, were never read by any detector in any session, including this one.

### QA Engineer

The tree's own tooling is exemplary (`run_all.rb` rejects zero-run fake passes, the red ledger fails both unregistered reds and stale entries, flake detection replays with a seed). The gaps are concentrated where the council looked hardest:

- Untested shared auth surfaces, verified by absence across `RAILS/test/` and `__shared/test/`: `Shared::SsoToken`, `Shared::StripeBilling.sync!` and both webhook controllers (only the static plans.yml contract exists), two-factor verify and gate, `PasswordsActions`/`SessionsActions`/`AccountSecurityActions` at the shared level. Defect 1.1 (reset normalization) survived precisely because no test owns that lookup.
- brgen: magic-link sign-in (`sessions#request_magic`/`sessions#magic`, `routes.rb:72-74`) has no test; the subscription `BillingController` has none.
- amber: `SsoController` and both payment webhook controllers untested; the reduced-motion system test (`test/system/analytics_reduced_motion_test.rb`) and the 7.0:1 contrast floor test (`test/muted_ink_contrast_test.rb`) are the patterns to copy for the missing ones.
- bsdports: the suite admits the half that the live bug lived in (`test/integration/authorization_matrix_test.rb:15-18`), and the dead `verified` clause of `nvd_operator?` is untestable by construction.
- master: 7 integration tests pin bytes, CSP and origins — good — and zero tests exercise particles rendering, the worker's offline matrix, or reduced-motion behavior.

### Maintainer

Stale names are the tree's one honest debt, and they are concentrated, not scattered:

- `pub4` persists at 20 sites across `__shared/app` and `brgen/app` — consent cookie `pub4_consent` (`consent_helper.rb:9`), TOTP issuer `"pub4"` (`two_factor_auth.rb:7`), idempotency prefix `pub4:idempotency:v2:` (`idempotency.rb:40`), protocol constant `"pub4-commerce-v1"` (`commerce.rb:7`), and `brgen/app/controllers/well_known_controller.rb:57` advertises the pub4 GitHub URL to every fediverse peer. The cookie, cache and protocol forms are pinned to stored data and browsers: each is a migration with a compatibility story, not a rename.
- The deploy lane's own gate is broken in this checkout: `_deploy.sh:44` tests `$SRC_DIR`, defined nowhere (the only occurrence in the repo), so under `set -u` the pipeline aborts before its own guard; and `_deploy.sh:11` sources `${_deploy_sh_dir:h}/OPENBSD/lib/ruby_select.sh`, a path that does not exist here (`OPENBSD/` holds README, TODO, data, mirror). The guard written to catch exactly this — `repo_hygiene_contract_test.rb:171-182` — only extracts helpers under the literal `${_deploy_sh_dir}/` prefix, so the `:h` form is exempt from its own check. A dormant pipeline is fine; a dormant pipeline whose guard cannot see its broken lines is a trap for whoever revives it.
- apps.yml carries a stale comment (`apps.yml:110`, "Only Brgen is admitted to stores" against amber's `store: true` at line 394) and duplicates five planned rows from apps.horizon.yml against its own rule at line 15.
- `amber/app/jobs/embed_garment_job.rb` is dead by design and kept only because the production queue never drained (103 rows, no supervisor — stated in source); `queue_hygiene.rake` exists to compensate. The operational debt is documented; the drain still has not happened.
- Small shapes worth one line each: `brgen/app/controllers/partner/programs_controller.rb:60-62` uses `nil unless` where the sibling uses `return unless`; `RAILS/_bundle.sh` `add_gem` writes to a relative `Gemfile` from unvalidated input and has no caller.

### Performance

Bounds are declared rather than assumed everywhere the survey looked: socket timeouts and byte caps in `outbound_http.rb`, node/depth budgets in `bsdports/app/models/dependency.rb:27-95`, per-port transactions sized for SQLite's single writer (`bsdports/app/services/ports/importer.rb:81-85`). Two money-adjacent exceptions violate the engine's own integer law and are dormant today: the fee calculation converts cents to Float before rounding (`brgen/engines/marketplace/app/models/marketplace/fees.rb:24`, gated on an operator-set rate), and the S2S postbacks send `(amount_cents / 100.0).round(2)` (`__shared/app/jobs/shared/s2s_postback_job.rb:53,61`) against the stated invariant in `money_display.rb:4-5`. Neither is live at current volume; both are the kind of thing that ships a rounding drift.

### Data Steward

- `Shared::StripeBilling.sync!` silently discards paid events when the user or plan cannot be resolved (`__shared/app/services/shared/stripe_billing.rb:92-93`, verified this session: `return unless user && Shared::BillingPlan.find(metadata["plan"])`). No logger call exists in the drop path. The survey read the webhook controller as answering success after `handle` returns — if that holds, Stripe stops retrying and the money is taken while the entitlement is never granted. The drop path is verified; the no-retry consequence is high-confidence inference until a test pins it. The engine's own doctrine names this shape: "a guard that looks present and does nothing" (`sso_token.rb:97-99`).
- `payment_paid.rb:50-55` keeps the legacy `brgen-order-{id}` regex fallback its own comment calls the historical bug — defensible as compatibility, but it deserves a loud comment boundary or a ledger row naming when it can die.
- amber persists AI output without its own whitelist: `amber/app/controllers/ai_controller.rb:45` writes `mood_effect`/`life_phase` straight from parsed LLM JSON while the sibling write at line 34 guards `sparks_joy` with `.in?([true, false])`. Off-list strings survive into the enum-backed scopes (`item.rb:72`) and silently miss.

### Accessibility and Typographer

- amber is the standard: contrast measured in-test with a stated floor, reduced motion proven by a system test that forces the preference and asserts counters never animate. Copy that pattern; it is the only place in the fleet where a11y claims are tests.
- The master face references 23 `var(--…)` tokens and defines zero (`master/index.html`; verified this session). Every palette-dependent declaration — the `failed` danger cue, select borders, placeholder ink — resolves to UA defaults. It reads acceptably only because `color-scheme: dark` supplies dark defaults. Define the palette or inline the values; a rendered capture decides which.
- The face's breathing and voice ripple continue under reduced motion (`index.html:289-291`), documented as intended at 158-161. That is an operator-rendered choice; the council's only ask is a recorded WCAG 2.3.3 ruling so the intent and the standard are reconciled somewhere findable.
- The offline worker falls back only for `/` (`master/worker.js:21-22`); `/about` and `/preview` route but are neither cached nor fallback-covered.
- bsdports' own stylesheet carries zero `prefers-reduced-motion` blocks; coverage depends on the shared stack it loads. Verified as a fact about its own sheet; the shared-stack coverage is a hypothesis worth one grep and one rendered check in the next mission.

## Peer critiques (one round, recorded dissent)

- Architect to Security: the permanent session cookie may be a deliberate PWA retention choice, not an oversight — the smallest safe change is server-side idle expiry, not touching the cookie flags three owners deep. Confirm intent before either.
- Skeptic to Data Steward: the Stripe no-retry consequence is inference, not measurement. The next mission should prove it with a webhook controller test before anyone touches `sync!`; the drop-path silence alone justifies the logger.
- Security to Maintainer: agreed the `pub4` renames are migrations — the ledger is the right form, a repo-wide sed is the wrong one. The TOTP issuer string is the one member with no stored-data coupling and can move first.
- QA to Architect: before extracting the Stripe webhook shell, note amber's handler is a strict subset of brgen's — the extraction must not smuggle brgen-only behavior into amber, and each app's throttle limit is its own decision.
- Maintainer to QA: an `SsoToken` test does not need cross-app machinery to start — the nonce-replay path is testable with the engine's existing fixtures. Start there; the full cross-app journey test can follow the deploy-lane fix.

## Recommendations, in the order a mission should take them

1. Repair the deploy lane's own gate: define or remove `$SRC_DIR`, restore or re-point the `OPENBSD/lib/ruby_select.sh` source, and widen the hygiene test's regex to admit the `${_deploy_sh_dir:h}/` form. Until then the tree's most safety-critical shell cannot even be exercised from this checkout.
2. Close the money silence: log and dead-letter the `StripeBilling.sync!` drop path, and add the first behavioral test of `verify!`/`sync!`.
3. Auth hardening batch, each with its failing test first: password-reset normalization, TOTP consumption, magic-link token digests, server-side session expiry. Include `Shared::EmailVerification` in bsdports' `User` (or delete the dead clause and rename the gate to what it actually verifies) and close the concern's fail-open.
4. Decide the master-face token block with a rendered capture, and give `posts_controller#share` either a compensating origin check or a comment naming the Web Share Target contract it serves.
5. Open the `pub4` ledger as named migrations with compatibility notes; fix the two free members (NodeInfo repository URL, TOTP issuer) immediately.
6. Drain the amber queue that keeps `embed_garment_job` alive, then delete it; reconcile the apps.yml comment and planned-row duplication with apps.horizon.yml.

## Status

Overall: INCONCLUSIVE — source evidence only. No detector, test or render receipt was produced this session, and no source file was changed; this log is the deliverable. Findings above carry their evidence classes: line-verified reads, survey reads cited at their location, and labeled hypotheses. They are leads for a mission that can verify at the boundary, in the order given.
