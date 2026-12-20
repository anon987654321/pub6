# Use-case critique session — Cluster D (Failure, tenancy & system boundaries)

2026-12-20. Fourth session of the campaign in
`use_case_critique_campaign_20261220.md`. Focus: semantic judgment against
tenant isolation, commerce ledger vs live payment path, and OpenBSD / deploy
failure domains.

Structured critique. Isolation tests, failure injection, and off-host
rehearsal remain the acceptance path. Nothing is closed.

## Seats engaged

Security · Data Steward · Reliability · Architect · Ethics & Policy ·
Skeptic · Maintainer · QA Engineer · (Theo de Raadt seat for OpenBSD)

## D1 — Tenant isolation under concurrent use

**Source observations**
- City selected by Host; `ActsAsTenant.current_tenant` set from city record;
  cleared on refuse.
- Controllers routinely scope by `Current.city` / `ActsAsTenant.current_tenant`.
- Some paths deliberately use `ActsAsTenant.without_tenant` (e.g. channel
  lookup); footer links peer apexes without changing tenant context.
- Business verification and other host-scoped resources check tenant.

**Persona pressure**
- **Security / Data Steward:** Can data or presence leak across city/tenant
  boundaries under race, mis-set tenant, or a `without_tenant` path that is
  broader than intended? Every `without_tenant` block is a potential
  isolation hole and must be justified and tested.
- **Architect / Reliability:** Is tenant context established before any
  user-data read, and restored/cleared on every exit path (including
  exceptions and background jobs)?
- **Skeptic:** Unit tests that set a single tenant do not prove isolation
  under concurrent requests for different cities on the same process.

**Evidence gap:** Isolation tests under concurrent multi-tenant load;
adversarial review of every `without_tenant` and cross-tenant helper;
confirmation that background jobs and broadcasts carry the correct tenant.
No live multi-tenant soak is claimed here.

**Next:** Concurrent isolation test plan; Security + Data Steward review of
`without_tenant` call sites; job/broadcast tenant audit.

## D2 — Commerce ledger vs live payment path

**Source observations**
- Shared idempotency concern (`Shared::Idempotency`) with cache keys still
  carrying a historical `pub4:` prefix (named migration, not a rename).
- Append-only credit/entitlement ledger was previously noted in RAILS backlog
  as existing in `__shared` commerce services; it does not replace live
  payment paths.
- Takeaway and marketplace have payment-related tests (e.g. Vipps); Stripe
  entitlement is required for the business plan.
- RAILS backlog still lists live payment and store acceptance as open.

**Persona pressure**
- **Data Steward / Reliability:** When a payment provider fails, retries, or
  double-delivers, does the append-only ledger remain the source of truth for
  entitlements, or can the live path and the ledger diverge?
- **Ethics & Policy / Skeptic:** Idempotency keys and ledger entries must make
  double-charge and silent entitlement grant impossible to overlook. A
  historical key prefix is a migration story, not a runtime defect, but the
  failure modes around it must be tested.
- **QA Engineer:** Provider-staging and failure-injection journeys are still
  operator/credential gated; unit green on ledger helpers is not payment
  acceptance.

**Evidence gap:** Ledger + failure injection (provider timeout, duplicate
callback, partial refund). Explicit reconciliation between ledger state and
provider state. Live charges remain gated.

**Next:** Scripted failure cases against the ledger and idempotency layer;
Data Steward + Reliability ballot; keep live payment on the existing
operator-dependent list.

## D3 — OpenBSD / deploy failure domains

**Source observations**
- Mirror contains pf, httpd, relayd, nsd, acme-client, rc.d, daily/weekly.
- OPENBSD TODO: uptime inventory, relayd failure propagation, and bounded
  exact-revision off-host verification have source repairs; native parsers,
  guarded admission, signed-zone preservation, serial locks, failure
  rollback, and interrupted-release recovery still need proof.
- Playlist subdomain gap across city apexes is documented (only `brgen.no`
  carries `playlist.`; others have `radio.` only) — a concrete cross-surface
  failure mode.
- Live vm23 deploy, DNSSEC at registrars, and console-gated items remain
  operator-dependent.

**Persona pressure**
- **Reliability / Security / Maintainer:** What is the cascade when relayd,
  NSD, or ACME fails? Is rollback exact-revision and serial, or can a partial
  deploy leave the host serving mixed revisions or broken WebSocket
  forwarding?
- **Theo de Raadt seat / Architect:** Guarded configuration admission and
  signed-zone preservation are non-negotiable; temporary unsigned admission
  is not a DNSSEC PASS and must not be treated as one.
- **Skeptic:** Source checks and `sh -n`/`ksh -n` receipts are necessary; they
  are not native runtime or installed-host acceptance.

**Evidence gap:** Off-host failure rehearsal (still gated on authorization).
Playlist subdomain consistency across apexes is a concrete, source-visible
gap that can be fixed without live deploy but must be fixed together
(address record + relayd keypair + ACME name). Console-gated items stay
console-gated.

**Next:** (1) Source-level playlist subdomain reconciliation plan across the
ten apexes that lack it; (2) off-host failure rehearsal when authorized;
(3) do not claim DNSSEC or vm23 acceptance from offline checks.

## Cross-cutting semantic observations

1. **Tenant isolation is a load-bearing invariant.** Every `without_tenant`
   and every background path is a critical review target; concurrent
   multi-tenant tests are the right evidence class.
2. **Ledger vs live payment is the classic dual-write problem.** The
   append-only ledger is only as strong as its behaviour under provider
   failure and retry; unit tests on the happy path are insufficient.
3. **OpenBSD failure domains are mostly operator-gated**, but the playlist
   subdomain inconsistency is a clear, fixable cross-surface bug that
   produces real user-facing 404s today and should not wait for vm23.
4. **Honesty about temporary unsigned delegations and non-E2E** must continue
   to appear at the decision point, not only in TODOs and READMEs.
5. **No production completion claims.** Off-host evidence below closes the
   scripted gaps while browser soak, provider staging and vm23 stay open.

## Off-host execution evidence — 2026-12-20

- **D1:** [d77ad56](https://github.com/anon987654321/pub6/commit/d77ad56ccc877d99ef8ea8765e47dd948f349c6c)
  added a two-thread, two-connection tenant isolation test. It passed twice at
  2 runs and 12 assertions. The combined `without_tenant` review and concurrent
  suite passed 7 runs and 30 assertions. Browser-backed live soak remains
  INCONCLUSIVE.
- **D2:** [1ec6992](https://github.com/anon987654321/pub6/commit/1ec6992c447ed951c3884e17e19b582f0fb3847d)
  injected provider timeout and partial-refund state into Vipps. The retry kept
  one idempotency key and the partial refund sent only the unreconciled amount.
  The combined append-only ledger, Stripe reconciliation, duplicate callback,
  signed webhook and Vipps suite passed 28 runs and 66 assertions. Provider
  staging remains INCONCLUSIVE.
- **D3:** Playlist source reconciliation landed in
  [f86a664](https://github.com/anon987654321/pub6/commit/f86a664ba700a6b16d1cf9c3a3ab2708095fee18)
  and [ea280f1](https://github.com/anon987654321/pub6/commit/ea280f119551788aa77b57b4559a7addb8eeb9c7).
  The disposable-directory rollback rehearsal executed real `mv` operations,
  preserved the SQLite storage directory, restored exact revision and shared
  source after full and partial activation failure, and waited for restored
  health. The current exact-revision cutover subset of
  `test_dnssec_contract.rb` passed 5 runs and 126 assertions.
  `test_rails_release.rb` passed 131 runs and 914 assertions. Nothing ran on
  vm23. Native OpenBSD and production acceptance remain INCONCLUSIVE.

## Required follow-ups (in order)

1. Browser-backed tenant isolation soak when available (D1).
2. Provider-staging payment acceptance when credentials are available (D2).
3. Native OpenBSD and vm23 acceptance under separate deploy authority (D3).
4. Persona ballots on the above; promote durable findings into standing
   intents that name their evidence class.

## Status

Cluster D off-host acceptance is now evidenced. Live browser soak, provider
staging, native OpenBSD, deploy and registrar work remain correctly gated and
INCONCLUSIVE. Mechanical form was not the subject of this session.

