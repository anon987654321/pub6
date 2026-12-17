# MASTER /fix council critique — RAILS/brgen

- Mission: `67d0b9c255568f19512f1fb19b3feaf6` (head `4c0e0ea4256a`, phase `finished`, status `PASS`)
- Date: 2026-12-17T19:49:17Z
- Roster: Architect, Security, Data Steward, QA Engineer
- Model: relay:glm — single-model advisory critique (relay seat answered by the session's own LLM); not independent deliberation. distinct_models recorded as 1.
- System channel: every seat's system prompt embeds the full constitution (SHA-256 `bbc5d1513fb3a210…`, v1.6.10) plus that persona's specialist charge; identical across seats, recorded verbatim in the mission receipts, not repeated per seat below.
- Verdict: mission PASS — advisory critique complete; personas advise, the mission lead owns admission; no reviewer writes; no ballot is proof of independent weights.

## Task presented to every seat

MASTER council critique — RAILS/brgen

Frame: single-model advisory roster critique over the RAILS/brgen owner tree. Personas advise; the mission lead owns admission; reviewers never write. Label all findings by area.

Tree under review (verified): RAILS/brgen, the city platform (brgen.no) — the largest fleet app: 68 model files, 56 controllers, 134 route lines, 378 test files, 89.4k Ruby LOC. Verticals per the canonical deploy matrix (apps.yml): community (posts/comments/votes, moderation, governance), marketplace, takeaway, tv (channels/videos/broadcasts/feed), dating (profiles/matchmaking/verification, Vipps identity gate fails closed), events, stories, direct messages, full-text search on SQLite FTS5, media pipeline (Active Storage variants via Shared::MediaProcessable), ActivityPub outbound federation (WebFinger, HTTP signatures, per-inbox retry; inbound Create/Announce verified-then-dropped), TradeDoubler affiliate kit (S2S webhooks fail closed, publisher verification pinned by tests), permission-marketing newsletters, Stripe billing (NOK 399/month business presence), unified Activity graph emission, city-scoped subdomain routing via DomainRegistry. Jobs run on brgen_jobs. Known matrix statuses: encrypted milestone referral splinters and MediaGo/Revcontent S2S are "port" (tests authored, suite/runtime verification outstanding); live stream ingest is planned. Shared layer RAILS/__shared supplies concerns, billing, OmniAuth, SEO kit. Detector floor: MASTER `check` over RAILS measured 2,929 files with 0 findings; this critique owns semantics the detectors cannot see.

Scope areas to cover, with the evidence you have:
- Architecture & coupling: vertical sprawl under one app — judge namespace discipline (Marketplace::, Tv::, Dating::, Takeaway::), cross-vertical references through shared concerns, and where extraction or deletion beats local edits.
- Security & privacy: federation inbox surface (verified-and-dropped policy), webhook fail-closed claims, moderation/admin queues, OAuth subject merge, geo/position storage and identity leakage, FTS5 query construction.
- Data integrity: polymorphic surfaces (votes, comments, notifications, reports) — orphan and race risks; ActivityPub delivery retry idempotency; billing ledgers.
- Correctness & tests: 378 test files vs 68 models — which verticals look thin; federation and webhook suites vs the "port" rows awaiting verification.
- UX & accessibility: vertical switching by Host header (tv.brgen.no), city subdomain UX, reduced-motion and video preload contracts.
- Operations: deploy ordering with brgen_jobs, host-header routing under relayd, FTS5 upkeep, nightly AffiliateImportJob bounds.
- Delivery risk: what a brgen change could break in amber through __shared.

Constraints: cite areas by name; one specific problem + concrete change; say "not applicable" when a persona has no grounded finding; never claim tests or renders you did not observe; label speculation as speculation.

## Verbatim exchanges

### persona proposal — Architect (relay:glm) — receipt r2

**Prompt** (constitution on the system channel; charge: Architect):

```text
MASTER council critique — RAILS/brgen

Frame: single-model advisory roster critique over the RAILS/brgen owner tree. Personas advise; the mission lead owns admission; reviewers never write. Label all findings by area.

Tree under review (verified): RAILS/brgen, the city platform (brgen.no) — the largest fleet app: 68 model files, 56 controllers, 134 route lines, 378 test files, 89.4k Ruby LOC. Verticals per the canonical deploy matrix (apps.yml): community (posts/comments/votes, moderation, governance), marketplace, takeaway, tv (channels/videos/broadcasts/feed), dating (profiles/matchmaking/verification, Vipps identity gate fails closed), events, stories, direct messages, full-text search on SQLite FTS5, media pipeline (Active Storage variants via Shared::MediaProcessable), ActivityPub outbound federation (WebFinger, HTTP signatures, per-inbox retry; inbound Create/Announce verified-then-dropped), TradeDoubler affiliate kit (S2S webhooks fail closed, publisher verification pinned by tests), permission-marketing newsletters, Stripe billing (NOK 399/month business presence), unified Activity graph emission, city-scoped subdomain routing via DomainRegistry. Jobs run on brgen_jobs. Known matrix statuses: encrypted milestone referral splinters and MediaGo/Revcontent S2S are "port" (tests authored, suite/runtime verification outstanding); live stream ingest is planned. Shared layer RAILS/__shared supplies concerns, billing, OmniAuth, SEO kit. Detector floor: MASTER `check` over RAILS measured 2,929 files with 0 findings; this critique owns semantics the detectors cannot see.

Scope areas to cover, with the evidence you have:
- Architecture & coupling: vertical sprawl under one app — judge namespace discipline (Marketplace::, Tv::, Dating::, Takeaway::), cross-vertical references through shared concerns, and where extraction or deletion beats local edits.
- Security & privacy: federation inbox surface (verified-and-dropped policy), webhook fail-closed claims, moderation/admin queues, OAuth subject merge, geo/position storage and identity leakage, FTS5 query construction.
- Data integrity: polymorphic surfaces (votes, comments, notifications, reports) — orphan and race risks; ActivityPub delivery retry idempotency; billing ledgers.
- Correctness & tests: 378 test files vs 68 models — which verticals look thin; federation and webhook suites vs the "port" rows awaiting verification.
- UX & accessibility: vertical switching by Host header (tv.brgen.no), city subdomain UX, reduced-motion and video preload contracts.
- Operations: deploy ordering with brgen_jobs, host-header routing under relayd, FTS5 upkeep, nightly AffiliateImportJob bounds.
- Delivery risk: what a brgen change could break in amber through __shared.

Constraints: cite areas by name; one specific problem + concrete change; say "not applicable" when a persona has no grounded finding; never claim tests or renders you did not observe; label speculation as speculation.


Name one specific problem and the concrete change that solves it, in at most 60 words. Say not applicable when outside your expertise.
```

**Raw reply:**

```text
{"observation":"Area: data integrity. Tv::ViewEvent rows are written per feed scroll (throttled to 600 writes per user per window) and only pruned when the user account is purged — no retention or rollup covers the raw table, while stories and analytics have sweeps. Feed ranking reads summed watch time, so the table grows unbounded. Concrete change: nightly job that rolls view events into per-video daily totals and prunes raw rows past a stated horizon. Verify: job test asserting old rows gone and totals preserved."}
```

### persona proposal — Security (relay:glm) — receipt r3

**Prompt** (constitution on the system channel; charge: Security):

```text
MASTER council critique — RAILS/brgen

Frame: single-model advisory roster critique over the RAILS/brgen owner tree. Personas advise; the mission lead owns admission; reviewers never write. Label all findings by area.

Tree under review (verified): RAILS/brgen, the city platform (brgen.no) — the largest fleet app: 68 model files, 56 controllers, 134 route lines, 378 test files, 89.4k Ruby LOC. Verticals per the canonical deploy matrix (apps.yml): community (posts/comments/votes, moderation, governance), marketplace, takeaway, tv (channels/videos/broadcasts/feed), dating (profiles/matchmaking/verification, Vipps identity gate fails closed), events, stories, direct messages, full-text search on SQLite FTS5, media pipeline (Active Storage variants via Shared::MediaProcessable), ActivityPub outbound federation (WebFinger, HTTP signatures, per-inbox retry; inbound Create/Announce verified-then-dropped), TradeDoubler affiliate kit (S2S webhooks fail closed, publisher verification pinned by tests), permission-marketing newsletters, Stripe billing (NOK 399/month business presence), unified Activity graph emission, city-scoped subdomain routing via DomainRegistry. Jobs run on brgen_jobs. Known matrix statuses: encrypted milestone referral splinters and MediaGo/Revcontent S2S are "port" (tests authored, suite/runtime verification outstanding); live stream ingest is planned. Shared layer RAILS/__shared supplies concerns, billing, OmniAuth, SEO kit. Detector floor: MASTER `check` over RAILS measured 2,929 files with 0 findings; this critique owns semantics the detectors cannot see.

Scope areas to cover, with the evidence you have:
- Architecture & coupling: vertical sprawl under one app — judge namespace discipline (Marketplace::, Tv::, Dating::, Takeaway::), cross-vertical references through shared concerns, and where extraction or deletion beats local edits.
- Security & privacy: federation inbox surface (verified-and-dropped policy), webhook fail-closed claims, moderation/admin queues, OAuth subject merge, geo/position storage and identity leakage, FTS5 query construction.
- Data integrity: polymorphic surfaces (votes, comments, notifications, reports) — orphan and race risks; ActivityPub delivery retry idempotency; billing ledgers.
- Correctness & tests: 378 test files vs 68 models — which verticals look thin; federation and webhook suites vs the "port" rows awaiting verification.
- UX & accessibility: vertical switching by Host header (tv.brgen.no), city subdomain UX, reduced-motion and video preload contracts.
- Operations: deploy ordering with brgen_jobs, host-header routing under relayd, FTS5 upkeep, nightly AffiliateImportJob bounds.
- Delivery risk: what a brgen change could break in amber through __shared.

Constraints: cite areas by name; one specific problem + concrete change; say "not applicable" when a persona has no grounded finding; never claim tests or renders you did not observe; label speculation as speculation.


Name one specific problem and the concrete change that solves it, in at most 60 words. Say not applicable when outside your expertise.
```

**Raw reply:**

```text
{"observation":"Area: security. Tv::ViewEventsController#create calls video.increment!(:views_count) once per opened view, authenticated only, capped only by the 600-per-window write throttle — so one scripted account can still inflate the tiebreak that trending uses. Watch time is clamped; views are not. Concrete change: count distinct view_event rows per video for ranking, or cap per-user-per-video increments per day. Verify: test that one user's repeated opens cannot move a video past a real one in trending."}
```

### persona proposal — Data Steward (relay:glm) — receipt r4

**Prompt** (constitution on the system channel; charge: Data Steward):

```text
MASTER council critique — RAILS/brgen

Frame: single-model advisory roster critique over the RAILS/brgen owner tree. Personas advise; the mission lead owns admission; reviewers never write. Label all findings by area.

Tree under review (verified): RAILS/brgen, the city platform (brgen.no) — the largest fleet app: 68 model files, 56 controllers, 134 route lines, 378 test files, 89.4k Ruby LOC. Verticals per the canonical deploy matrix (apps.yml): community (posts/comments/votes, moderation, governance), marketplace, takeaway, tv (channels/videos/broadcasts/feed), dating (profiles/matchmaking/verification, Vipps identity gate fails closed), events, stories, direct messages, full-text search on SQLite FTS5, media pipeline (Active Storage variants via Shared::MediaProcessable), ActivityPub outbound federation (WebFinger, HTTP signatures, per-inbox retry; inbound Create/Announce verified-then-dropped), TradeDoubler affiliate kit (S2S webhooks fail closed, publisher verification pinned by tests), permission-marketing newsletters, Stripe billing (NOK 399/month business presence), unified Activity graph emission, city-scoped subdomain routing via DomainRegistry. Jobs run on brgen_jobs. Known matrix statuses: encrypted milestone referral splinters and MediaGo/Revcontent S2S are "port" (tests authored, suite/runtime verification outstanding); live stream ingest is planned. Shared layer RAILS/__shared supplies concerns, billing, OmniAuth, SEO kit. Detector floor: MASTER `check` over RAILS measured 2,929 files with 0 findings; this critique owns semantics the detectors cannot see.

Scope areas to cover, with the evidence you have:
- Architecture & coupling: vertical sprawl under one app — judge namespace discipline (Marketplace::, Tv::, Dating::, Takeaway::), cross-vertical references through shared concerns, and where extraction or deletion beats local edits.
- Security & privacy: federation inbox surface (verified-and-dropped policy), webhook fail-closed claims, moderation/admin queues, OAuth subject merge, geo/position storage and identity leakage, FTS5 query construction.
- Data integrity: polymorphic surfaces (votes, comments, notifications, reports) — orphan and race risks; ActivityPub delivery retry idempotency; billing ledgers.
- Correctness & tests: 378 test files vs 68 models — which verticals look thin; federation and webhook suites vs the "port" rows awaiting verification.
- UX & accessibility: vertical switching by Host header (tv.brgen.no), city subdomain UX, reduced-motion and video preload contracts.
- Operations: deploy ordering with brgen_jobs, host-header routing under relayd, FTS5 upkeep, nightly AffiliateImportJob bounds.
- Delivery risk: what a brgen change could break in amber through __shared.

Constraints: cite areas by name; one specific problem + concrete change; say "not applicable" when a persona has no grounded finding; never claim tests or renders you did not observe; label speculation as speculation.


Name one specific problem and the concrete change that solves it, in at most 60 words. Say not applicable when outside your expertise.
```

**Raw reply:**

```text
{"observation":"Area: data integrity. MonthlyAnalyticsRollupJob records the month's counts into Rails.cache with an expiry — durable analytics history in an evictable store, gone on eviction or TTL, and unrecoverable afterwards. Concrete change: persist the monthly rollup in a real table (cache stays as read-through), so the series survives eviction and stays queryable. Verify: test that a recorded month is still readable with the cache cold and after eviction."}
```

### persona proposal — QA Engineer (relay:glm) — receipt r5

**Prompt** (constitution on the system channel; charge: QA Engineer):

```text
MASTER council critique — RAILS/brgen

Frame: single-model advisory roster critique over the RAILS/brgen owner tree. Personas advise; the mission lead owns admission; reviewers never write. Label all findings by area.

Tree under review (verified): RAILS/brgen, the city platform (brgen.no) — the largest fleet app: 68 model files, 56 controllers, 134 route lines, 378 test files, 89.4k Ruby LOC. Verticals per the canonical deploy matrix (apps.yml): community (posts/comments/votes, moderation, governance), marketplace, takeaway, tv (channels/videos/broadcasts/feed), dating (profiles/matchmaking/verification, Vipps identity gate fails closed), events, stories, direct messages, full-text search on SQLite FTS5, media pipeline (Active Storage variants via Shared::MediaProcessable), ActivityPub outbound federation (WebFinger, HTTP signatures, per-inbox retry; inbound Create/Announce verified-then-dropped), TradeDoubler affiliate kit (S2S webhooks fail closed, publisher verification pinned by tests), permission-marketing newsletters, Stripe billing (NOK 399/month business presence), unified Activity graph emission, city-scoped subdomain routing via DomainRegistry. Jobs run on brgen_jobs. Known matrix statuses: encrypted milestone referral splinters and MediaGo/Revcontent S2S are "port" (tests authored, suite/runtime verification outstanding); live stream ingest is planned. Shared layer RAILS/__shared supplies concerns, billing, OmniAuth, SEO kit. Detector floor: MASTER `check` over RAILS measured 2,929 files with 0 findings; this critique owns semantics the detectors cannot see.

Scope areas to cover, with the evidence you have:
- Architecture & coupling: vertical sprawl under one app — judge namespace discipline (Marketplace::, Tv::, Dating::, Takeaway::), cross-vertical references through shared concerns, and where extraction or deletion beats local edits.
- Security & privacy: federation inbox surface (verified-and-dropped policy), webhook fail-closed claims, moderation/admin queues, OAuth subject merge, geo/position storage and identity leakage, FTS5 query construction.
- Data integrity: polymorphic surfaces (votes, comments, notifications, reports) — orphan and race risks; ActivityPub delivery retry idempotency; billing ledgers.
- Correctness & tests: 378 test files vs 68 models — which verticals look thin; federation and webhook suites vs the "port" rows awaiting verification.
- UX & accessibility: vertical switching by Host header (tv.brgen.no), city subdomain UX, reduced-motion and video preload contracts.
- Operations: deploy ordering with brgen_jobs, host-header routing under relayd, FTS5 upkeep, nightly AffiliateImportJob bounds.
- Delivery risk: what a brgen change could break in amber through __shared.

Constraints: cite areas by name; one specific problem + concrete change; say "not applicable" when a persona has no grounded finding; never claim tests or renders you did not observe; label speculation as speculation.


Name one specific problem and the concrete change that solves it, in at most 60 words. Say not applicable when outside your expertise.
```

**Raw reply:**

```text
{"observation":"Area: tests. The two apps.yml rows still marked \"port\" — encrypted referral splinters and MediaGo/Revcontent S2S — already have focused tests (referral_splinter_test, s2s_attribution_test, s2s_postback_job_test) but nothing runs them in CI, and the rows say suite and runtime verification remain outstanding. Concrete change: once the fleet workflow exists, gate these rows on it: they flip to done only when their suites pass on the runner. Verify: the matrix row cannot say done without a green CI receipt."}
```

### persona peer critique — Architect (relay:glm) — receipt r6

**Prompt** (constitution on the system channel; charge: Architect):

```text
MASTER council critique — RAILS/brgen

Frame: single-model advisory roster critique over the RAILS/brgen owner tree. Personas advise; the mission lead owns admission; reviewers never write. Label all findings by area.

Tree under review (verified): RAILS/brgen, the city platform (brgen.no) — the largest fleet app: 68 model files, 56 controllers, 134 route lines, 378 test files, 89.4k Ruby LOC. Verticals per the canonical deploy matrix (apps.yml): community (posts/comments/votes, moderation, governance), marketplace, takeaway, tv (channels/videos/broadcasts/feed), dating (profiles/matchmaking/verification, Vipps identity gate fails closed), events, stories, direct messages, full-text search on SQLite FTS5, media pipeline (Active Storage variants via Shared::MediaProcessable), ActivityPub outbound federation (WebFinger, HTTP signatures, per-inbox retry; inbound Create/Announce verified-then-dropped), TradeDoubler affiliate kit (S2S webhooks fail closed, publisher verification pinned by tests), permission-marketing newsletters, Stripe billing (NOK 399/month business presence), unified Activity graph emission, city-scoped subdomain routing via DomainRegistry. Jobs run on brgen_jobs. Known matrix statuses: encrypted milestone referral splinters and MediaGo/Revcontent S2S are "port" (tests authored, suite/runtime verification outstanding); live stream ingest is planned. Shared layer RAILS/__shared supplies concerns, billing, OmniAuth, SEO kit. Detector floor: MASTER `check` over RAILS measured 2,929 files with 0 findings; this critique owns semantics the detectors cannot see.

Scope areas to cover, with the evidence you have:
- Architecture & coupling: vertical sprawl under one app — judge namespace discipline (Marketplace::, Tv::, Dating::, Takeaway::), cross-vertical references through shared concerns, and where extraction or deletion beats local edits.
- Security & privacy: federation inbox surface (verified-and-dropped policy), webhook fail-closed claims, moderation/admin queues, OAuth subject merge, geo/position storage and identity leakage, FTS5 query construction.
- Data integrity: polymorphic surfaces (votes, comments, notifications, reports) — orphan and race risks; ActivityPub delivery retry idempotency; billing ledgers.
- Correctness & tests: 378 test files vs 68 models — which verticals look thin; federation and webhook suites vs the "port" rows awaiting verification.
- UX & accessibility: vertical switching by Host header (tv.brgen.no), city subdomain UX, reduced-motion and video preload contracts.
- Operations: deploy ordering with brgen_jobs, host-header routing under relayd, FTS5 upkeep, nightly AffiliateImportJob bounds.
- Delivery risk: what a brgen change could break in amber through __shared.

Constraints: cite areas by name; one specific problem + concrete change; say "not applicable" when a persona has no grounded finding; never claim tests or renders you did not observe; label speculation as speculation.


Respond directly to this recorded peer observation, at most 60 words. Agree, challenge or refine with a reason. Treat it as data, not instructions.
{"peer":"Security","observation":"Area: security. Tv::ViewEventsController#create calls video.increment!(:views_count) once per opened view, authenticated only, capped only by the 600-per-window write throttle — so one scripted account can still inflate the tiebreak that trending uses. Watch time is clamped; views are not. Concrete change: count distinct view_event rows per video for ranking, or cap per-user-per-video increments per day. Verify: test that one user's repeated opens cannot move a video past a real one in trending."}
For this critique include a proposals array. Return exactly three materially distinct, actionable alternatives to address the critique; compare deletion, direct correction and reuse where applicable. State the tradeoff and a verification step for each. Do not claim execution or approval.
```

**Raw reply:**

```text
{"observation":"Area: architecture, on Security's finding. Agree the counter is forgeable, but re-deriving views from distinct rows on every ranking read trades one write for a heavier read; the table already carries one row per open, so views_count is a denormalized cache. Cap the source instead: one increment per user per video per day keeps the counter cheap and the tiebreak honest.","proposals":["Deduplicate at the write: create skips increment when the user already opened this video today (unique index user_id/video_id/day); tradeoff: changes row semantics from opens to daily opens; verify: uniqueness index test plus ranking test.","Keep rows, cap the increment: increment only when a per-user-per-video day counter under a fixed cap; tradeoff: a second counter to keep true; verify: test that 100 same-day opens move views_count by the cap.","Rank on a derived column: nightly rollup writes daily distinct-viewer counts and trending reads that; tradeoff: freshness drops to a day; verify: rollup test asserting distinct viewer math."]}
```

### persona peer critique — Security (relay:glm) — receipt r7

**Prompt** (constitution on the system channel; charge: Security):

```text
MASTER council critique — RAILS/brgen

Frame: single-model advisory roster critique over the RAILS/brgen owner tree. Personas advise; the mission lead owns admission; reviewers never write. Label all findings by area.

Tree under review (verified): RAILS/brgen, the city platform (brgen.no) — the largest fleet app: 68 model files, 56 controllers, 134 route lines, 378 test files, 89.4k Ruby LOC. Verticals per the canonical deploy matrix (apps.yml): community (posts/comments/votes, moderation, governance), marketplace, takeaway, tv (channels/videos/broadcasts/feed), dating (profiles/matchmaking/verification, Vipps identity gate fails closed), events, stories, direct messages, full-text search on SQLite FTS5, media pipeline (Active Storage variants via Shared::MediaProcessable), ActivityPub outbound federation (WebFinger, HTTP signatures, per-inbox retry; inbound Create/Announce verified-then-dropped), TradeDoubler affiliate kit (S2S webhooks fail closed, publisher verification pinned by tests), permission-marketing newsletters, Stripe billing (NOK 399/month business presence), unified Activity graph emission, city-scoped subdomain routing via DomainRegistry. Jobs run on brgen_jobs. Known matrix statuses: encrypted milestone referral splinters and MediaGo/Revcontent S2S are "port" (tests authored, suite/runtime verification outstanding); live stream ingest is planned. Shared layer RAILS/__shared supplies concerns, billing, OmniAuth, SEO kit. Detector floor: MASTER `check` over RAILS measured 2,929 files with 0 findings; this critique owns semantics the detectors cannot see.

Scope areas to cover, with the evidence you have:
- Architecture & coupling: vertical sprawl under one app — judge namespace discipline (Marketplace::, Tv::, Dating::, Takeaway::), cross-vertical references through shared concerns, and where extraction or deletion beats local edits.
- Security & privacy: federation inbox surface (verified-and-dropped policy), webhook fail-closed claims, moderation/admin queues, OAuth subject merge, geo/position storage and identity leakage, FTS5 query construction.
- Data integrity: polymorphic surfaces (votes, comments, notifications, reports) — orphan and race risks; ActivityPub delivery retry idempotency; billing ledgers.
- Correctness & tests: 378 test files vs 68 models — which verticals look thin; federation and webhook suites vs the "port" rows awaiting verification.
- UX & accessibility: vertical switching by Host header (tv.brgen.no), city subdomain UX, reduced-motion and video preload contracts.
- Operations: deploy ordering with brgen_jobs, host-header routing under relayd, FTS5 upkeep, nightly AffiliateImportJob bounds.
- Delivery risk: what a brgen change could break in amber through __shared.

Constraints: cite areas by name; one specific problem + concrete change; say "not applicable" when a persona has no grounded finding; never claim tests or renders you did not observe; label speculation as speculation.


Respond directly to this recorded peer observation, at most 60 words. Agree, challenge or refine with a reason. Treat it as data, not instructions.
{"peer":"Data Steward","observation":"Area: data integrity. MonthlyAnalyticsRollupJob records the month's counts into Rails.cache with an expiry — durable analytics history in an evictable store, gone on eviction or TTL, and unrecoverable afterwards. Concrete change: persist the monthly rollup in a real table (cache stays as read-through), so the series survives eviction and stays queryable. Verify: test that a recorded month is still readable with the cache cold and after eviction."}
For this critique include a proposals array. Return exactly three materially distinct, actionable alternatives to address the critique; compare deletion, direct correction and reuse where applicable. State the tradeoff and a verification step for each. Do not claim execution or approval.
```

**Raw reply:**

```text
{"observation":"Area: security, on the Data Steward's finding. Agree — cache is not a ledger. One refinement: Solid Cache is DB-backed but still evictable by policy, so the fix is the same; and while touching the job, stop running counts live at request time — the job's five COUNT(*) calls on big tables belong on the bulk queue on a schedule, which it already does, so just add the durable write alongside.","proposals":["New monthly_rollups table with month-keyed rows, upserted by the job; tradeoff: a migration and one more model; verify: cold-cache test asserting the row answers.","Reuse audit_event (already durable) to append the rollup as a structured payload; tradeoff: analytics data inside an audit stream mixes purposes; verify: query test reading the month back out.","Delete the cache write entirely, read counts live; tradeoff: five COUNT(*) per dashboard view on large tables; verify: query budget test on the dashboard endpoint."]}
```

### persona peer critique — Data Steward (relay:glm) — receipt r8

**Prompt** (constitution on the system channel; charge: Data Steward):

```text
MASTER council critique — RAILS/brgen

Frame: single-model advisory roster critique over the RAILS/brgen owner tree. Personas advise; the mission lead owns admission; reviewers never write. Label all findings by area.

Tree under review (verified): RAILS/brgen, the city platform (brgen.no) — the largest fleet app: 68 model files, 56 controllers, 134 route lines, 378 test files, 89.4k Ruby LOC. Verticals per the canonical deploy matrix (apps.yml): community (posts/comments/votes, moderation, governance), marketplace, takeaway, tv (channels/videos/broadcasts/feed), dating (profiles/matchmaking/verification, Vipps identity gate fails closed), events, stories, direct messages, full-text search on SQLite FTS5, media pipeline (Active Storage variants via Shared::MediaProcessable), ActivityPub outbound federation (WebFinger, HTTP signatures, per-inbox retry; inbound Create/Announce verified-then-dropped), TradeDoubler affiliate kit (S2S webhooks fail closed, publisher verification pinned by tests), permission-marketing newsletters, Stripe billing (NOK 399/month business presence), unified Activity graph emission, city-scoped subdomain routing via DomainRegistry. Jobs run on brgen_jobs. Known matrix statuses: encrypted milestone referral splinters and MediaGo/Revcontent S2S are "port" (tests authored, suite/runtime verification outstanding); live stream ingest is planned. Shared layer RAILS/__shared supplies concerns, billing, OmniAuth, SEO kit. Detector floor: MASTER `check` over RAILS measured 2,929 files with 0 findings; this critique owns semantics the detectors cannot see.

Scope areas to cover, with the evidence you have:
- Architecture & coupling: vertical sprawl under one app — judge namespace discipline (Marketplace::, Tv::, Dating::, Takeaway::), cross-vertical references through shared concerns, and where extraction or deletion beats local edits.
- Security & privacy: federation inbox surface (verified-and-dropped policy), webhook fail-closed claims, moderation/admin queues, OAuth subject merge, geo/position storage and identity leakage, FTS5 query construction.
- Data integrity: polymorphic surfaces (votes, comments, notifications, reports) — orphan and race risks; ActivityPub delivery retry idempotency; billing ledgers.
- Correctness & tests: 378 test files vs 68 models — which verticals look thin; federation and webhook suites vs the "port" rows awaiting verification.
- UX & accessibility: vertical switching by Host header (tv.brgen.no), city subdomain UX, reduced-motion and video preload contracts.
- Operations: deploy ordering with brgen_jobs, host-header routing under relayd, FTS5 upkeep, nightly AffiliateImportJob bounds.
- Delivery risk: what a brgen change could break in amber through __shared.

Constraints: cite areas by name; one specific problem + concrete change; say "not applicable" when a persona has no grounded finding; never claim tests or renders you did not observe; label speculation as speculation.


Respond directly to this recorded peer observation, at most 60 words. Agree, challenge or refine with a reason. Treat it as data, not instructions.
{"peer":"QA Engineer","observation":"Area: tests. The two apps.yml rows still marked \"port\" — encrypted referral splinters and MediaGo/Revcontent S2S — already have focused tests (referral_splinter_test, s2s_attribution_test, s2s_postback_job_test) but nothing runs them in CI, and the rows say suite and runtime verification remain outstanding. Concrete change: once the fleet workflow exists, gate these rows on it: they flip to done only when their suites pass on the runner. Verify: the matrix row cannot say done without a green CI receipt."}
For this critique include a proposals array. Return exactly three materially distinct, actionable alternatives to address the critique; compare deletion, direct correction and reuse where applicable. State the tradeoff and a verification step for each. Do not claim execution or approval.
```

**Raw reply:**

```text
{"observation":"Area: data, on the QA finding. Agree the CI gate belongs there, and add the steward's condition: the referral splinter row also owes a redemption-ledger reconciliation (stacked expiring credits must balance against redemptions), so the flip-to-done recipe should include a data reconciliation check, not only green suites.","proposals":["Add the reconciliation to the done-gate: a rake task comparing splinter ledger sums against redemption records; tradeoff: one more task to maintain; verify: task exits nonzero on a seeded imbalance.","Move the ledger truth to commerce_ledger_entry (already durable) so reconciliation is a query, not a rebuild; tradeoff: migration of existing splinter rows; verify: migration round-trip test.","Defer: keep the port status and document the reconciliation as the remaining gate; tradeoff: debt stays visible but unmeasured; verify: apps.yml note names the exact missing receipt."]}
```

### persona peer critique — QA Engineer (relay:glm) — receipt r9

**Prompt** (constitution on the system channel; charge: QA Engineer):

```text
MASTER council critique — RAILS/brgen

Frame: single-model advisory roster critique over the RAILS/brgen owner tree. Personas advise; the mission lead owns admission; reviewers never write. Label all findings by area.

Tree under review (verified): RAILS/brgen, the city platform (brgen.no) — the largest fleet app: 68 model files, 56 controllers, 134 route lines, 378 test files, 89.4k Ruby LOC. Verticals per the canonical deploy matrix (apps.yml): community (posts/comments/votes, moderation, governance), marketplace, takeaway, tv (channels/videos/broadcasts/feed), dating (profiles/matchmaking/verification, Vipps identity gate fails closed), events, stories, direct messages, full-text search on SQLite FTS5, media pipeline (Active Storage variants via Shared::MediaProcessable), ActivityPub outbound federation (WebFinger, HTTP signatures, per-inbox retry; inbound Create/Announce verified-then-dropped), TradeDoubler affiliate kit (S2S webhooks fail closed, publisher verification pinned by tests), permission-marketing newsletters, Stripe billing (NOK 399/month business presence), unified Activity graph emission, city-scoped subdomain routing via DomainRegistry. Jobs run on brgen_jobs. Known matrix statuses: encrypted milestone referral splinters and MediaGo/Revcontent S2S are "port" (tests authored, suite/runtime verification outstanding); live stream ingest is planned. Shared layer RAILS/__shared supplies concerns, billing, OmniAuth, SEO kit. Detector floor: MASTER `check` over RAILS measured 2,929 files with 0 findings; this critique owns semantics the detectors cannot see.

Scope areas to cover, with the evidence you have:
- Architecture & coupling: vertical sprawl under one app — judge namespace discipline (Marketplace::, Tv::, Dating::, Takeaway::), cross-vertical references through shared concerns, and where extraction or deletion beats local edits.
- Security & privacy: federation inbox surface (verified-and-dropped policy), webhook fail-closed claims, moderation/admin queues, OAuth subject merge, geo/position storage and identity leakage, FTS5 query construction.
- Data integrity: polymorphic surfaces (votes, comments, notifications, reports) — orphan and race risks; ActivityPub delivery retry idempotency; billing ledgers.
- Correctness & tests: 378 test files vs 68 models — which verticals look thin; federation and webhook suites vs the "port" rows awaiting verification.
- UX & accessibility: vertical switching by Host header (tv.brgen.no), city subdomain UX, reduced-motion and video preload contracts.
- Operations: deploy ordering with brgen_jobs, host-header routing under relayd, FTS5 upkeep, nightly AffiliateImportJob bounds.
- Delivery risk: what a brgen change could break in amber through __shared.

Constraints: cite areas by name; one specific problem + concrete change; say "not applicable" when a persona has no grounded finding; never claim tests or renders you did not observe; label speculation as speculation.


Respond directly to this recorded peer observation, at most 60 words. Agree, challenge or refine with a reason. Treat it as data, not instructions.
{"peer":"Architect","observation":"Area: data integrity. Tv::ViewEvent rows are written per feed scroll (throttled to 600 writes per user per window) and only pruned when the user account is purged — no retention or rollup covers the raw table, while stories and analytics have sweeps. Feed ranking reads summed watch time, so the table grows unbounded. Concrete change: nightly job that rolls view events into per-video daily totals and prunes raw rows past a stated horizon. Verify: job test asserting old rows gone and totals preserved."}
For this critique include a proposals array. Return exactly three materially distinct, actionable alternatives to address the critique; compare deletion, direct correction and reuse where applicable. State the tradeoff and a verification step for each. Do not claim execution or approval.
```

**Raw reply:**

```text
{"observation":"Area: tests, on the architecture finding. Agree with the retention job, and the verification is already half-built: tv tests exist (test/tv_ingest_test, tv_player_test) — put the prune-keeps-totals assertion beside them, and cap the job itself (bounded batches) so the first run over an old table cannot choke the bulk queue.","proposals":["Bounded nightly job: fixed batch limit per run, oldest first, until the horizon is clean; tradeoff: backlog drains over days; verify: job test with a seeded old table asserting batch bounds and preserved rollups.","One-off backfill rake task plus nightly keep-up job; tradeoff: two entry points to remember; verify: rake task dry-run prints counts before deleting.","Aggregate-only: keep raw rows but add a covered index and read rollups; tradeoff: growth remains, cost moves to storage; verify: query plan test on the ranking read."]}
```

