# RAILS backlog

Baseline: [`4dc75b0`](https://github.com/anon987654321/pub6/commit/4dc75b06d86b7873b548b9a19de10306babb4d23), 2026-12-13. Governed by [MASTER constitution](../MASTER/constitution.yml). This file owns the RAILS entries moved from the [original execution index](https://github.com/anon987654321/pub6/blob/4dc75b06d86b7873b548b9a19de10306babb4d23/MASTER/TODO.md); [MASTER/TODO.md](../MASTER/TODO.md) retains cross-tree orchestration, historical receipts and the complete cosmetic inventory. Existing source and feature ledgers remain authoritative. Open items may be partial, evidence-only, blocked or awaiting a decision. No new runtime test or deployment is claimed here.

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
5. Review all product surfaces and shared components using actual browser captures, preserve design identity and localized About/README parity. Cosmetic inventory 151–240 is in [MASTER/TODO.md](../MASTER/TODO.md#execution-order). Verify media descriptions, thumbnail privacy and accessible controls.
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

GLM sandbox receipts, 2026-12-24, offline hosted Debian 13 sandbox, user-space Ruby 3.4.13 (LibreSSL 4.4.1, verified via `OpenSSL::OPENSSL_LIBRARY_VERSION`), node v24.23.0, Chrome for Testing 159.0.8154.107, no vm23. At main [`fbc0180`](https://github.com/anon987654321/pub6/commit/fbc0180), after reconciling upstream: `master check RAILS` PASS, 0 findings across 3946 measured files (447 at binary level, 1 by declared allowance); `ruby RAILS/test/run_all.rb` exited 0 — 153 contract files, 753 runs, 0 red; `node --test RAILS/test/*.test.mjs` exited 0 with 141 passing tests. Brgen frozen bundle installed (`bundle check` exit 0), `db:prepare` and `db:seed` exited 0, `dartsass:build` artifact checks PASS. The first screen rendered on Falcon loopback with `Host: brgen.no`: HTTP 200, 388 KB HTML, `title` Bergen, `main#main-content`, the seeded Norwegian feed and consent cues captured at 1366×900 and 390×844; `brgen_first_screen_in_chrome` closed below. Seeding emitted libvips tile warnings on generated demo media; avatars render as identicons. Tenant isolation rendered in the same lane: brgen.no and lsangeles.com on one Falcon process both returned HTTP 200 with distinct titles (Bergen / Los Angeles), locales and feed content; Bergen appears on the Los Angeles page only in the deliberate city-network footer nav and the operator address. No app CI lane, messenger journey or live deployment acceptance ran in this sandbox; those keep their rows.

- `shared-010` — Compact actions size by context, not `.button-small`. Fresh Amber and Brgen CSS builds contain no such class; Amber renders compact wardrobe actions without a size class.
- `shared-029` — Embed thumbnails use the first-party cache. Brgen renders the cached thumbnail without an external image or iframe; Amber serves cached bytes and does not contact a provider on a cache miss.

Verified off-host at `3230910` with Ruby 4.0.5 and LibreSSL 4.4.1; no live acceptance inferred. The refinement ledger owns status.

## Convergence and evidence

Migrated workstream entries retain their identifiers and historical wording. Reconcile them against live owners; an entry is not proof of a defect.
- [ ] `search_quality` — Search relevance, explanations and quality corpus
- [ ] `moderation_governance` — Moderation evidence, appeals and audit
- [x] `amber_similarity_right_sized` — The [Amber wardrobe similarity contract](amber/README.md#architecture) passed 7 tests and 26 assertions. Item-page integration and real-catalogue acceptance remain open under their existing entries.
- [ ] `brgen_place_directory` — One city-scoped Places directory shared by Maps, Events, Marketplace and Takeaway, with stable public slugs
- [x] `messenger_device_presence` — The [Messenger device-presence contract](brgen/README.md#brgen-messenger) passed 14 tests and 91 assertions. Live device journeys remain open.
- [ ] `commerce_ledger_first` — Append-only idempotent credits and entitlement ledger before any new payment path
- [x] `brgen_cold_start_feed` — The [Brgen Following fallback](brgen/README.md#architecture) passed its feed and controller suites with 24 tests and 140 assertions.
- [ ] `rails_product_completion` — Production marketplace/auth/media flows
- [x] `rails_current_revision_acceptance` — All RAILS application contracts, app CI lanes and shared checks on one current revision
- [ ] `rails_host_seo_indexability` — Canonical-host SEO and indexability across the public RAILS surfaces
- [ ] `rails_budgets_and_ratchets` — Fresh-build CSS, JavaScript, PWA and responsive budgets remain under their measured ceilings
- [ ] `rails_focused_feature_acceptance` — Focused billing, API, identity, Radio import, sharing, concurrency, account-merge and marketplace regressions
  - Off-host serial run at `1d897cd`: Amber 34/139, Brgen 439/1714 (one skipped capture regression). The capture repair passed 23 tests/126 assertions with no skips against stubbed Dintero. Parallel execution and the remaining API acceptance are unproved; no live charge was attempted.

## Capability leads

Picked/open are historical labels, not permission to build an aspirational feature. Reconcile overlaps with the canonical active and horizon ledgers.
- [ ] `brgen_ai_feed_ranking` (picked) — AI feed ranking
- [ ] `brgen_creator_monetization` (open) — creator monetization
- [ ] `brgen_activitypub_inbound` (open) — inbound ActivityPub storage
- [ ] `brgen_recurring_events` (open) — recurring events / ticketing beyond an external link
- [ ] `brgen_city_population_seeds` (open) — city population in seeds
- [ ] `brgen_art_ad_banner` (open) — minimal art-directed sponsored banner
- [ ] `messenger_webrtc_calls` (open) — messenger voice and video calls (WebRTC)
- [x] `messenger_notify_suppression` (picked) — Covered by the device-presence contract above.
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
- [x] `brgen_first_screen_in_chrome` — Rendered in Chrome for Testing 159.0.8154.107 at main `fbc0180`, Falcon loopback with `Host: brgen.no`: HTTP 200, 388 KB HTML, `title` Bergen, `main#main-content`, the seeded Norwegian feed and consent cues captured at 1366×900 and 390×844 ([desktop](test/screenshots/screenshot_brgen_first_screen_desktop.png), [mobile](test/screenshots/screenshot_brgen_first_screen_mobile.png)).
- [x] `tenant_isolation_live` — Rendered in Chrome for Testing 159.0.8154.107 at main `fbc0180`, one Falcon process, two apex hosts: brgen.no (title Bergen, Norwegian feed) and lsangeles.com (title Los Angeles, English feed, [capture](test/screenshots/screenshot_brgen_tenant_isolation_losangeles.png)). No cross-tenant feed content; no live deployment claim.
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

## Council follow-ups at `cd3a46e7`

From `COUNCIL_LOGS/rails_council_critique_glm_cd3a46e7.md` (indexed in
`COUNCIL_LOGS/INDEX.md`); evidence classes stated there.

- [x] Drop-log assertion on the stripe billing warn line — landed with the dead-letter work below; asserted against the live message in `stripe_billing_test`.
- [x] Auth hardening batch, failing test first: TOTP consumption, magic-link token digests, server-side session expiry — landed 2026-12-18 on user-space Ruby 3.4.13 with real suite receipts (brgen full suite 2880 runs; the ROTP drift unit bug fixed alongside: its drift arguments are seconds, not steps).
- [x] One session policy owner for the cookie flags/expiry/rotation triple ownership — landed 2026-12-19: `Shared::SessionPolicy` (`__shared/lib/shared/session_policy.rb`) owns the flag shape and re-exports `MAX_AGE`; the store initializer, the signed `session_id` cookie and the fingerprint marker all read it; rotation named in the policy header. Contract test in `cross_subdomain_session_test`; suites authored, not run (no Rails lane).
- [x] `billing:reconcile[7]` reports drift against current Stripe subscriptions from recent events and stored drops. Read-only. Pagination and drift tested with a stubbed provider.
- [x] Retire substring-matching rescues tree-wide on the `OutOfStockError` precedent — landed 2026-12-19: the last one (`payouts_controller` classifying the held guard by `"held"`) rescues the typed `Marketplace::PayoutHeldError`; `payout_test` pins the raise and the bare-`ArgumentError` contract.
- [x] Shared::FeedSlots::CADENCE owns feed spacing in both apps.
- [x] Integer minor units end-to-end — `fees.rb` was already integer (`dff8f597`, before the 9aa7c41e critique carried the lead forward; verified by source, the citation was stale); `s2s_postback_job.rb` now composes the MediaGo decimal and the Revcontent whole dollars from integer minor units with no Float on the path; wire values pinned by `s2s_postback_job_test`.
- [x] `LinkEmbedRefreshJob` accepts only Post. Amber exercises rejection of other model names. The bare-constant residual is retired too: the model resolves by name through `safe_constantize` and fails closed with the same `ArgumentError` in an app without the model.
- [x] Stripe request tests in Amber and Brgen, Dintero requests in Marketplace. All three password apps test normalized reset delivery and an identical response for unknown addresses.

## Design council follow-ups at `1eaa737a`

From `COUNCIL_LOGS/design_council_redesign_glm_20261219.md` (indexed in
`COUNCIL_LOGS/INDEX.md`), receipted for MASTER in
[`../MASTER/COUNCIL_LOGS/design_methodology_internalisation_glm_20261219.md`](../MASTER/COUNCIL_LOGS/design_methodology_internalisation_glm_20261219.md).
The methodology rows are internalised through constitution v1.6.14, the three
deterministic detectors and the `apps.yml` product_intent block; the proposed
visual palette routes through `design_tokens.yml` with rendered contrast
evidence, not through this log. What remains open is exactly the
render-dependent set, INCONCLUSIVE because source never proves pixels:

- [ ] Render-dependent council rows — the redesign table's rows 1 (front-page
  selection), 10 (compact Playlist player), 11 (compact Marketplace comparison
  view), 12 (Takeaway cost-first layout priority), 13 (Dating personality-led
  prominence), 14 (TV discovery versus playback), 17 (Amber reduced to Today,
  Wardrobe and Discover), 18 (remembered Amber starting view;
  INTERACTION_CONTINUITY is the law) and 19 (optional mannequin interaction)
  each need a blind rendered comparison through
  `MASTER/lib/master/visual_candidates.rb` under the AESTHETIC_CONVERGENCE
  ladder before any landing. Adopting a row on wireframes alone is a
  constitutional violation, not an acceptance.

  Current rendered evidence, 2026-12-20: [`a626f7a`](https://github.com/anon987654321/pub6/commit/a626f7aa8a5a5a041c7bbc89c8b847ede1a69de3)
  records current-main Chromium journeys for A1, A4, C1 and C2. It repairs a
  measured C1 first-visit defect: at 390 by 844 the consent sheet covered the
  empty Marketplace action by 59 pixels; after the scoped mobile repair the
  action ends at 676.6 pixels and the sheet starts at 695 pixels, with HTTP
  200, no console errors and the chrome contract green at 9 runs / 102
  assertions. Empty fixtures cannot prove comparison or cost-first choice;
  every council row above remains open for its named candidate evidence.

  A3 compact-player repair, 2026-12-21: a 390 by 844 Chromium capture showed
  the `compact=1` embed was structurally and visually the full vertical: queue,
  comments and a second fixed transport remained below the essential player.
  [`a32b1c3`](https://github.com/anon987654321/pub6/commit/a32b1c3b1286abffb79f2c3fa6f665408d7416d6)
  removes those three full-player regions only from compact embeds, renders the
  compact state server-side and retains play, keyboard-reachable seek, both
  time readings, waveform and now-playing state. The focused render contract
  passed twice at 1 run / 12 assertions; the surrounding Playlist render
  suites passed at 31 runs / 181 assertions. A post-repair browser request
  ended in `ERR_EMPTY_RESPONSE`, so the new pixels and listening sample remain
  **INCONCLUSIVE** and row 10 stays open rather than being closed on source or
  integration-render evidence.

  A4 same-place handoff repair, 2026-12-21:
  [`757e96b`](https://github.com/anon987654321/pub6/commit/757e96bb1f929017b9bf413c7f21110454e2ba7b)
  makes the already-shared `Place` record navigable in both directions. Event
  pages already linked to Maps; Maps place pages now list only published,
  upcoming events attached to that same record beside their existing Takeaway
  and Marketplace destinations. Adding the declared `Place#events` nullify
  dependency also removed `Place <- events.place_id` from the tested foreign-
  key gap inventory. Maps, Place, Event and dependency suites passed at 34
  runs / 121 assertions. This is runtime substrate and rendered-response
  evidence; the screen-reader journey required by A4 remains **INCONCLUSIVE**.

  C1 comparison repair, 2026-12-21:
  [`d60902a`](https://github.com/anon987654321/pub6/commit/d60902ada031fa5bf0e53af34c9aed37f9dcee90)
  replaces the former sort-only claim with a public, same-category comparison
  of up to four listings. It keeps price, condition, seller, rating, location
  and delivery aligned in a keyboard-scrollable table; the query stays inside
  the current city tenant and rejects incompatible categories or currencies.
  The comparison test passed twice at 3 runs / 17 assertions. The focused
  Marketplace set passed at 28 runs / 138 assertions, locale parity passed at
  11 runs / 386 assertions, and `master check RAILS/brgen` passed with zero
  findings across 1,885 measured files. Rendered, timed and screen-reader
  acceptance remain **INCONCLUSIVE**, so design-council row 11 stays open.

  B3 block/report evidence repair, 2026-12-21:
  [`96f1860`](https://github.com/anon987654321/pub6/commit/96f1860918c2aa092535d91ac4bc72d6a3563160)
  records new blocks, lifted blocks and new reports in the append-only audit
  stream. The report event deliberately excludes the reporter's free-text
  details, which remain on the restricted report. The repair also removed the
  racy model-level uniqueness check that prevented `create_or_find_by!` from
  making a repeated block request idempotent; the database unique index remains
  the concurrency authority. Blocking, reporting, account block review and
  moderation audit suites passed at 26 runs / 141 assertions with no failures,
  errors or skips. Follow-up [`2e62045`](https://github.com/anon987654321/pub6/commit/2e620452a21f2ff70a23d4ffaa11ac6e726a2c23)
  adds English and Norwegian summaries and repairs `AuditEvent#summary` for a
  bare strict-loading row; its focused audit, locale and workflow suites passed
  at 30 runs / 244 assertions. Real-browser keyboard and screen-reader journeys remain
  **INCONCLUSIVE**, so B3 stays open.

## Micro and nano refinement campaign — 2026-12-19

Operator-approved candidates, not confirmed defects. Reconcile existing implementations and ledgers; record source, acceptance criterion and exact-revision evidence. Close duplicates with evidence. Discover equivalent opportunities through /fix, compare candidates and stop at measured plateau. Preserve behaviour and rights.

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
- [x] MN-125 — Modal focus restoration. The shared dialog returned focus to its invoker on close, Escape, backdrop dismissal and turbo:before-render. Chromium 156 controller fixture with simulated Turbo events at [e32aaba](https://github.com/anon987654321/pub6/commit/e32aaba67d3b940199e9279f84a1d7a30be1f597).
- [x] MN-126 — Nested gesture conflicts. Nested carousels retain drag ownership inside dating cards and notification rows. Plain rows still accept gestures. The swipe axis suite passed 4/4. Chromium 156 controller fixture with simulated Turbo events at [e32aaba](https://github.com/anon987654321/pub6/commit/e32aaba67d3b940199e9279f84a1d7a30be1f597).
- [x] MN-127 — Horizontal versus vertical swipes.
- [ ] MN-128 — 44-pixel targets. Measured 2026-12-20 across the same capture set: every `<a>`/`<button>` the crawl saw at or above 44px tall except 1,852 instances of 17 selectors — inline prose links (20–22px), amber footer links (35px) and page-header title links. Buttons' inner label spans are not the target: the padded control around them meets the floor. The remaining instances are prose-adjacent targets, where the 44px floor competes with the reading line; a per-surface pass decides each.
- [x] MN-129 — Prevent double submissions. [36ff7f6](https://github.com/anon987654321/pub6/commit/36ff7f694c72f39b14cff71589257eb10e186f34) rejects a second Brgen composer event before and after deferred disabling. Both listener orders allow correction after validation and retry after unlock. `node --test RAILS/test/form_submit_controller.test.mjs` passed 9/9 twice. Chromium 156 also exercised native requestSubmit twice in one tick and again after turbo:submit-end in both listener orders. Each accepted submission preserved the named submitter. The fixture used a Stimulus stand-in and simulated Turbo completion.
- [x] MN-130 — Reversible optimistic updates. Shared chat restores an uncertain send for manual retry, reuses its token, removes the echo on success and preserves a newer draft on failure. Reconnect did not submit the changed draft. Chromium 156 controller fixture with simulated Turbo events at [e32aaba](https://github.com/anon987654321/pub6/commit/e32aaba67d3b940199e9279f84a1d7a30be1f597).

- [ ] MN-131 — Reduce author metadata.
- [ ] MN-132 — Photo cropping.
- [ ] MN-133 — Vote placement.
- [ ] MN-134 — Preserve feed position.
- [ ] MN-135 — Subtle new-post distinction.
- [ ] MN-136 — Empty following feed.
- [ ] MN-137 — Reduce repeated recommendations.
- [ ] MN-138 — Explain local relevance.
- [x] MN-139 — Preserve drafts.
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
- [x] MN-192 — Permission failures.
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
- [x] MN-205 — Pause rotation on interaction.
- [x] MN-206 — Carousel scroll trapping.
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
- [x] MN-219 — Offline PWA recovery.
- [ ] MN-220 — Stale release assets.

### Reconciliation — 2026-12-19

Receipts below were produced at revision `b372993` (rebased onto `0c0c4e2`; originally `a78b4e5` on `f5b1df8`). Host: Debian 13, Ruby 3.3.14, Node 24.22.3. No rendered capture or browser probe was available, so no perceptual claim is made here.

Implemented with source, acceptance and receipt:

- [x] MN-127 — Distinguish horizontal swipes from vertical scrolling. Source `RAILS/brgen/app/javascript/controllers/swipe_controller.js` (`axis`, `startY`, `_abortDrag`). Acceptance: a drag whose vertical movement exceeds its horizontal movement returns the card to the page without a transform; a horizontal drag still moves it; movement under six pixels locks no axis. Receipt: `node --test RAILS/test/swipe_axis_controller.test.mjs` — 3 tests, 0 failures; `ruby RAILS/test/swipe_controller_commit_test.rb` — 12 runs, 60 assertions, 0 failures.

Observed owners, no change needed in this pass:

- MN-124 — keyboard focus visibility: `RAILS/__shared/app/assets/stylesheets/_focus_ring.scss` owns the `:focus-visible` outline; `test/keyboard_reachable_controls_test.rb` 12 runs, 27 assertions.
- MN-125 — modal focus restoration: the native `<dialog>` element restores focus to its invoker on close; the vendored `@stimulus-components--dialog.js` calls `showModal()` and `close()` without replacing that behaviour.
- MN-126 — nested gesture conflicts: `swipe_dismiss_controller.js` documents `touch-action: pan-y`; `_dating_splash.scss` declares `pan-y pinch-zoom`.
- MN-128 — 44-pixel touch targets: `--tap-min: 44px` in `_dialect_tokens.scss`, applied by `_surface_signal.scss`, `_modal.scss`, `_search_yep.scss` and `_post_auth_prompt.scss`.
- MN-129 — accidental double submissions: `form_submit_controller.js` locks submit buttons and unlocks on `turbo:submit-end`, `turbo:before-cache` and `pageshow`; `swipe_controller_commit_test.rb` covers the refused-write path.
- MN-121 — Turbo scroll restoration: Turbo Drive restores history scroll natively and no local override exists; a custom restoration would be a new mechanism, not a refinement.

Evidence gaps that no source change can close here:

- MN-101..120 — nested containers, radii, the four-pixel grid, optical alignment, icon weights, neutral contrast, heading hierarchy, letter spacing, leading, measure, numerals, price typography, orphans and control baselines need identical rendered captures at actual size in both themes.
- MN-122, MN-123, MN-130 — loading jumps, skeleton dimensions and reversible optimistic updates need measured layout shift and interaction traces.
- MN-131..170 — feed, marketplace, takeaway and dating behaviour needs live data, seeded accounts and rendered states; several also need product decisions (sponsored labelling, location precision).
- MN-171..190 — playback continuity, shared player state, stream failures, map clustering, zoom and keyboard navigation need audio devices and map tiles.
- MN-191..210 — camera discovery, orientation, segmentation, mannequin proportions and editorial composition need real photographs, permissions and rendered comparison.
- MN-211..220 — N+1 queries, fragment cache effectiveness, image variants, layout shift and offline recovery need a running Rails app, database and network traces; this sandbox has neither simplecov nor a database.

Remaining unreconciled candidates, not confirmed defects: all entries not named above. `/fix` now surveys usability and aesthetics every pass; a candidate becomes a repair only when a rendered or measured defect is shown.

### Reconciliation — 2026-12-19, second pass

Receipts at revision `7c3cfec`. Host: Debian 13, Node 24.22.3.

- [x] MN-129 — Accidental double submissions. Source `RAILS/brgen/app/javascript/controllers/form_submit_controller.js`; the guard existed but had no acceptance. New `RAILS/test/form_submit_controller.test.mjs` proves the lock disables the submit button on the next tick, unlock restores it, a valid submit is left to Turbo, and a blank submit is cancelled without leaving the button dead. Receipt: `node --test test/form_submit_controller.test.mjs` — 5 pass, 0 fail.

### Disposition — 2026-12-19, third pass

Receipts at revision `ff7f986`.

New acceptance:

- [x] MN-125 — Restore focus after dismissal. `post_menu_controller.js` already returned focus to the trigger; `post_menu_controller.test.mjs` now proves show focuses the first item, close and Escape return focus, an outside click closes without stealing focus, and another key leaves it open. Receipt: 5 pass, 0 fail.

Covered by an existing owner:

- MN-121 — Turbo Drive restores scroll on history visits; a controller that overrode it would fight the platform.
- MN-126 — `swipe_controller.js` locks the gesture axis before acting; `test/swipe_controller.test.mjs`.
- MN-129 — `form_submit_controller.js`; `test/form_submit_controller.test.mjs` (5 pass).
- MN-130 — `__shared/frontend/optimistic_send_controller.js` keeps a failed line and removes it on retry; not re-tested here.

Evidence gap, needs a rendered page, both themes, a device or a database:

- MN-101..120, 122..124, 127..128, 131..220. A source-level pass cannot certify contrast, spacing, touch size, feed position, price clarity or map behaviour without rendering and data.

### Chromium 156 browser checks, 20 December 2026

At [b6358df](https://github.com/anon987654321/pub6/commit/b6358dff832d2dd285411857bce600b02ea0d353), all 68 local Node controller tests passed twice. Browser fixtures exercised the repository controllers with Stimulus bindings supplied by the test. No production services or physical camera were used.

- MN-139 — Typed offline, triggered pagehide before the debounce expired, awaited IndexedDB commit, reloaded and recovered the draft. Disconnect and discard have separate regression tests. Abrupt process termination can still interrupt storage.
- MN-192 — With Chromium camera permission denied, Amber requested its file input once, left the dialog closed and cleared the opening flag.
- MN-205 — Focus stopped the wardrobe timer. Reduced motion held the pause after blur. Restoring motion restarted one timer. Manual pause survived preference changes in the controller suite.
- MN-206 — At 320 and 390 CSS pixels, the vendored Swiper with mannequin options and pan-y styling advanced one slide horizontally with zero page movement. Vertical touchscreen drags then scrolled 317 and 320 px without changing slides.
- MN-219 — The offline mutation survived reload and a simulated HTTP 503. Concurrent replay calls produced one retry with the original idempotency key. The queue went from one entry to zero after success.


## Particle council — 2026-12-24

Reconcile with existing MN rows, particle contracts and visual checklist; these are candidate comparison gates, not a second queue or mandate to implement mutually exclusive alternatives. Apply PRESERVE_FIRST, PARTICLE_IDENTITY, REINISCH, PRODUCT_CHARACTER, REACH, TRUTHFUL_INTERFACE, AESTHETIC_CONVERGENCE, MEASURED_REFINEMENT and PRODUCTIVE_DISSENT. Keep unchanged baseline eligible; preserve 3,800 MASTER particles and distinct product geometry. Run off-host only. Record actual renders, audio and independent dissent; missing proof is INCONCLUSIVE. Close only after existing owner and acceptance evidence are reconciled.

- [ ] PC24-01 — Facial definition. Compare six candidates: baseline; redistribute eyes/mouth density; negative-space features; geometric depth; subtle asymmetry; redistribute peripheral particles. Acceptance: 3800 particles, recognizable silhouette and balanced renders.
- [ ] PC24-02 — Idle breathing. Compare six candidates: baseline; lower amplitude; coherent volume; bounded interval variation; settle after inactivity; static idle. Acceptance: no jitter/drift; reduced motion still.
- [ ] PC24-03 — Face state. Compare six candidates: listening orientation; thinking contraction; measured audio mouth; transient propagation; interruption reset; text-only uncertain states. Acceptance: actual state only; interruption tests.
- [ ] PC24-04 — Gaze. Compare six candidates: bounded pointer; eyes only; active input orientation; neutral return; deliberate tap; remove gaze. Acceptance: no pursuit distraction or touch interference.
- [ ] PC24-05 — Face composition. Compare six candidates: centered baseline; available-space sizing; recede during conversation; optical axis; remove decoration; compact reading presence. Acceptance: no clipping, shifts or obscured messages.
- [ ] PC24-06 — Mannequin anatomy. Compare six candidates: baseline; refine shoulders/waist/hips/ankles; anatomical anchors; neutral MASTER-derived head; volumetric density; reduced editorial silhouette. Acceptance: coherent anatomy and garment alignment.
- [ ] PC24-07 — Garment occlusion. Compare six candidates: translucent baseline; coverage regions; alpha masks; category metadata; ordered layers; separate garment fallback. Acceptance: hands/feet/exposed limbs and layering correct.
- [ ] PC24-08 — Garment alignment. Compare six candidates: static dressed pose; shared breath transform; stable anchors; affine transforms; category-specific deformation; suspend unsupported deformation. Acceptance: alignment during breath, resize and rotation.
- [ ] PC24-09 — Outfit exploration. Compare six candidates: manual selection; swipe; keyboard/tap; navigation persistence; garment crossfade; same-pose comparison. Acceptance: no auto rotation, scroll interception or lost selection.
- [ ] PC24-10 — Amber editorial. Compare six candidates: white baseline; lower mannequin contrast; negative space; editorial captions; optional stylist; garment-first comparison. Acceptance: garments primary and wardrobe task unobstructed.
- [ ] PC24-11 — Playlist signal geometry. Compare six candidates: bass compression; midrange displacement; treble articulation; transient disturbance; stereo balance; waveform-volume comparison. Acceptance: controlled audio fixtures and truthful response.
- [ ] PC24-12 — Musical intelligence. Compare six candidates: band normalization; dynamic adaptation; rhythmic detection; preserve microtiming; sustained/transient separation; simple vs elaborate analysis. Acceptance: swung hip-hop, industrial/dub techno, ambient and silence.
- [ ] PC24-13 — Playback continuity. Compare six candidates: persistent field; pause settling; hidden suspension; Turbo continuity; accessible controls; static unavailable-analysis fallback. Acceptance: no restart, duplicate audio context or invented activity.
- [ ] PC24-14 — Dating expression. Compare six candidates: heart baseline; neutral persistent sculpture; explicit compact/expansive choice; explicit motion choice; selected-interest geometry; static profile. Acceptance: no inferred traits or compatibility.
- [ ] PC24-15 — Dating mutual interaction. Compare six candidates: confirmed-like disturbance; confirmed-match alignment; persistent identities; pending/confirmed distinction; failure reset; text confirmation. Acceptance: server confirmation before match; no false presence.
- [ ] PC24-16 — Dating comfort. Compare six candidates: photos/bio primary; negative-space placement; quiet reading/composing; remove artificial urgency; accessible privacy/report/block; static comparison. Acceptance: task completion, comprehension, pressure and control.
- [ ] PC24-17 — Shared material. Compare six candidates: contract-only baseline; shared seed; pixel-aligned stipple; depth/density; semantic tokens; equivalent renderer consolidation. Acceptance: distinct geometry, consistent material, reduced duplication.
- [ ] PC24-18 — Lifecycle. Compare six candidates: one clock; shared reduced-motion detection; offscreen suspension; hidden document suspension; disconnect cleanup; on-demand static render. Acceptance: zero suspended callbacks and no leaked listeners.
- [ ] PC24-19 — Performance. Compare six candidates: Canvas 2D baseline; cache geometry; reuse buffers; bound DPR; measured adaptive frame rate; WebGL/worker only after bottleneck. Acceptance: CPU and frame-time improvement without identity loss.
- [ ] PC24-20 — Convergence. Compare six candidates: extend existing contract; reference renders; identical-condition candidate comparison; blinded independent review; record dissent/rejections; repeat until convergence. Acceptance: reproducible evidence and no unsupported PASS.
