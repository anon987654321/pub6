# Council critique: brgen, the brgen verticals, and amber — manual simulation

**Log id:** 20261219061132 · **Date:** 2026-12-19 (UTC) · **Subjects:** the brgen
owner tree (`RAILS/brgen`), its embedded verticals (marketplace, takeaway,
radio/playlist, radio/tv, dating, maps, messenger), and amber
(`RAILS/amber`) — a full-seat source critique played manually by one model.

**Method, stated honestly.** This is a *manual simulation*: no provider roster
was convened and no `council.rb` run executed; one model read the tree and
spoke every seat. The clone is restored in this sandbox, so every finding is
grounded in a fresh read at head `4bb7dec2`, cited by codepoint. No runtime
observation was made, so **no finding establishes an evidence class** — per
`MASTER/data/review_evidence_classes.yml`, a model's declaration is not proof;
every ballot below carries class `none`. Six candidate findings were raised,
challenged, and four were rejected on codepoint evidence; the rejections are
recorded here so the next reader inherits the check, not the silence. Where
the prior `posting_flows_council_20261219004622.md` log inferred amber's shape
from contract-test names (its clone was lost), this log corrects that
inference against the tree itself.

**Boundary claim.** This session claimed the `RAILS/COUNCIL_LOGS` landing
boundary and clears it with this landing. The standing claim of
`fix_pipeline_landing_glm_20261219` (MASTER and RAILS at `938f27a6`) was left
untouched — it is another session's boundary — but its freshness is recorded
as finding F6.

---

## Part 1 — Seated roster

Ten seats from the specialist roster (`MASTER/data/council_personas.yml`),
each reading the surfaces where it has standing:

| seat | standing in this critique |
| --- | --- |
| Reliability | job lifecycles, sweeps, external-API failure paths |
| Ethics & Policy | erasure, retention, location data, consent-adjacent money |
| Data Steward | purge coverage, retention decisions, index and schema facts |
| Security | webhook auth, SSRF surfaces, rate limits, fail-closed money paths |
| QA Engineer | failure semantics inside the purge jobs, silent-skip contracts |
| Maintainer | ledger hygiene, inconsistent failure philosophy inside one file |
| Architect | engine nesting, shared-engine law boundaries |
| Product Strategist | governance debt that becomes product risk (DNSSEC, trust) |
| Performance | deliberate right-sizing vs. hidden scans |
| Skeptic | reachability checks on every candidate before a ballot |

Surfaces read this session: brgen `ApplicationController`,
`PostsController`, `UserPurgeJob`, `TakeawayRefundSweepJob`,
`ExpiredStoriesSweepJob`, `config/routes.rb`, `config/recurring.yml`; dating
engine `PathCrossing`, `PathCrossingRecorder`, `PathCrossingsController`,
`LocationPing`, `Profile`, `Verification`; marketplace engine `Checkout`,
`KronerFields`, `Payout`, `Store`, `Listing`; messenger engine
`MessagesController`, `LinkPreviewFetchJob`; radio/playlist
`WhypEmbedResolver`; amber `UserPurgeJob`, `VippsPayment`, `VippsAgreement`,
`VippsController` (webhooks), `PrivacySetting`, `WearsWellWith`,
`WardrobeVisibilityPolicy`, `BillingController`, `config/routes.rb`; shared
`AccountSettingsController`, `AccountDeletion` concern, `UserAuthExtensions`,
`Billable`, `EndSubscriptionsJob`, `StripeBilling`, `config/routes/auth.rb`;
`RAILS/apps.yml`, `RAILS/COUNCIL_LOGS/INDEX.md`.

---

## Part 2 — Findings, in speaking order

### F1 · Reliability, seconded by Ethics & Policy — amber: the Vipps Recurring lifecycle can be entered but never exited by the merchant

`Payments::VippsAdapter` can create a recurring agreement and charge it
(`amber/app/services/payments/vipps_adapter.rb:55` `create_recurring_agreement`,
`:79` `charge_agreement`), the webhook mirrors inbound state changes
(`amber/app/controllers/webhooks/vipps_controller.rb:56-62`), and
`VippsAgreement::STATUSES` includes `STOPPED` — but **no code path in the
amber tree stops an agreement**. There is no adapter method for Vipps
Recurring's stop operation, no `EndSubscriptionsJob` equivalent for Vipps (the
Stripe counterpart exists and is wired:
`__shared/app/jobs/shared/end_subscriptions_job.rb:13-19` ends every
uncancelled Stripe plan on deletion), and `UserPurgeJob::DESTROY`
(`amber/app/jobs/user_purge_job.rb:18-53`) names neither `VippsAgreement`,
`VippsPayment`, `PaymentTransaction` nor `Entitlement` — with no "keep"
section recording why, against the file's own opening contract that "every
private relation is explicit." brgen's purge names its three dispositions
(destroy / nullify / keep) precisely so the next contributor cannot inherit
silence (`brgen/app/jobs/user_purge_job.rb:23-33`); amber's list inherits it.

The reachability fact, stated plainly: the creation path is **dormant** —
`rg "create_recurring_agreement|charge_agreement" amber/app` returns only the
definitions; `Shared::BillingController` checks out through Stripe
(`__shared/app/controllers/shared/billing_controller.rb:46-50`). Nobody is
being charged through Vipps Recurring today. The finding is therefore a
*before-first-use* boundary, not a live harm: the adapter was built to be
wired (its class comment describes the monthly charge as the design), and the
day it is wired, account deletion strands every ACTIVE agreement charging a
real bank credential for an entitlement bearer that no longer exists, with no
code, job, or row to stop it.

**Boundary:** add `VippsAdapter.stop_agreement` (Vipps Recurring
`PATCH …/agreements/{id}` → `STOPPED`) and a Vipps leg beside
`EndSubscriptionsJob`'s Stripe leg in the deletion path; name
`VippsAgreement` / `VippsPayment` / `PaymentTransaction` / `Entitlement` in
amber's purge with an explicit destroy-or-keep-with-reason decision (financial
records may be retained under bookkeeping obligations — but the decision must
be written, as brgen's job does). One reviewable boundary, landed before the
first production agreement is created.

### F2 · QA Engineer and Data Steward — brgen: the purge job can clear its own retry marker while personal rows survive

brgen's erasure is self-healing by design: a missing table raises before
anonymisation and the `deletion_scheduled_at` marker survives for tomorrow's
3:50am run (`brgen/app/jobs/user_purge_job.rb:256-262` `resolve!`,
`:131-133`). Two paths inside the same job bypass that design:

1. **Non-bang destroy.** `owned.find_each(&:destroy)`
   (`:152`) — `destroy` without `!` returns false when a `before_destroy`
   callback throws `:abort`, raising nothing. The loop continues,
   `anonymise` runs (`:159`), the marker is cleared, and the skipped rows —
   potentially a dating profile with its photographs — are never retried,
   because the job selects on the marker it just erased. amber's job uses
   `destroy!` everywhere and isolates per-user failures so the marker survives
   (`amber/app/jobs/user_purge_job.rb:75-82`, `:179-181`).
2. **Silent skip in the message-metadata pass.** `erase_authored_messages`
   resolves each model with `name.safe_constantize` and
   `next unless model&.table_exists?`
   (`brgen/app/jobs/user_purge_job.rb:188-195`) — a temporarily unavailable
   table silently skips receipt/notification/activity erasure on the
   user's private messages, while the DESTROY loop three lines away raises on
   exactly that condition. One file, two failure philosophies; only one of
   them keeps the promise in the file's own header comment.

No current `before_destroy` in the graph was found that aborts these models —
the defect is latent, not live. But the whole architecture of this job is
"the next person adding a table has to make the same decision rather than
inherit silence" (`:32-33`); the same honesty is owed to failure.

**Boundary:** in brgen's `UserPurgeJob`, use `destroy!` in both destroy loops
and make the message-metadata pass fail the run (raise) or record the skip on
a durable per-user marker, mirroring amber's `erase_result`; add a test that a
callback abort leaves the deletion marker intact.

### F3 · Ethics & Policy, seconded by Data Steward — brgen dating: last-seen coordinates are retained forever after dormancy

`Dating::LocationPing` stores ~110 m-precision coordinates (decimal 3,
`db/schema.rb:446-447`) with a five-minute logical TTL
(`path_crossing_recorder.rb:70`, `location_ping.rb:10` `active` scope). The
row is deleted when the profile stops being discoverable
(`profile.rb:147-152` `clear_location_ping_when_not_discoverable`) or at
account erasure (purge DESTROY, `user_purge_job.rb:43`) — but **nothing
deletes an expired row of a user who simply stops opening the app**. Their
profile stays visible, verified and discovery-enabled; the TTL hides the ping
from matching while the last-known coordinate sits in SQLite indefinitely.
One row per user (unique index, `schema.rb:454`), so this is not a growth
problem — it is a retention problem: storage limitation is a retention
principle, not an access principle, and 110 metres is home-adjacent
precision.

**Boundary:** a sweep in the house's own shape — `Dating::LocationPing.where(expires_at: ..1.day.ago).delete_all`
in a nightly slot beside the purge window, modeled on
`ExpiredStoriesSweepJob` (`app/jobs/expired_stories_sweep_job.rb`, bulk queue,
single-concurrency lock, "this is about the bytes"). Roughly ten lines plus a
test.

### F4 · Reliability — brgen takeaway: refunds Vipps refuses retry invisibly, forever

`TakeawayRefundSweepJob` picks up every `refund_owed` order every 15 minutes
and rescues each failure into `Rails.logger.error`
(`app/jobs/takeaway_refund_sweep_job.rb:14-18`). Retrying forever is right
(the money is owed); recording nothing is not. A sustained Vipps-refund
outage produces no marker on the order, no escalation, and nothing in the
operator's failure digest — the money owed to customers is visible only to
whoever greps logs. `queue_failure_digest_job.rb` digests *job-level*
failures, not rescued lines inside a successful run, so this surface has no
reader.

**Boundary:** after N failed attempts, stamp the order (e.g.
`refund_failed_attempts`) and surface the count in the failure digest — the
existing digest is the right pipe; the sweep just never writes into it.

### F5 · Product Strategist — fleet governance: "temporary" DNSSEC admission has no expiry to drift past

`RAILS/apps.yml:136-150` admits all fourteen owned domains under
`temporary_unsigned_delegations`, "operator-approved, 2026-12-10", with the
comment "Remove this list to require authenticated DNSSEC for every release
again." Nine days on, nothing records *when* the list is revisited: no review
date, no horizon entry, no ratchet. The house ratchets everything else —
budgets, red ledgers, cosmetic counts — and this list ratchets itself toward
permanent by omission.

**Boundary:** one line in `apps.yml` (a `review_by:` date) or a matching entry
in `apps.horizon.yml`, so the temporary state has a reader who is expected to
end it.

### F6 · Maintainer — RAILS ledger: a claim line that outlived its landing

`RAILS/COUNCIL_LOGS/INDEX.md:45` claims MASTER and RAILS at `938f27a6` for
`fix_pipeline_landing_glm_20261219`, yet the technique advisory's gated
candidates that session owned have landed (head is now `4bb7dec2` over
commits titled "candidate 1", "candidate 2", "candidate 4"). Per the index's
own rule, "a claim clears when its landing lands." It may be a live session —
this critique did not touch it — but a claims line that outlives its landing
by days is exactly the drift the claims protocol exists to prevent.

**Disposition: record only.** The owning session (or the next ledger-landing
session that can see it is finished) clears it.

---

## Part 3 — Reciprocal critique

**Skeptic → F1 (Reliability/Ethics).** "Dormant code charges nobody. You
cannot ballot a live-money defect out of an adapter with no callers." Ethics
concedes the severity class (before-first-use, not live harm) and holds the
boundary: the adapter's own class comment states the design intent
("while it is ACTIVE and each charge succeeds, the user holds
entitlement_name"), so first wiring is the plan, and the exit path must exist
on the day the entry path ships, not after the first stranded mandate.
Reliability adds: `EndSubscriptionsJob` is the proof the deletion path knows
it owes this — the Vipps leg is simply missing from the shape its own Stripe
leg established.

**Product Strategist → F3 (Ethics/Data).** "One row per user, deleted on
opt-out, TTL-hidden from matching — call this a leak and you must call every
`last_seen_at` column a leak." Ethics: the difference is that a
`last_seen_at` timestamp discloses a fact the user chose to publish by being
active; a retained coordinate discloses where they sleeps, was not chosen for
publication, and survives precisely because the user left. Data Steward
notes the boundary costs one index-friendly `delete_all` on an indexed
`expires_at` column (`schema.rb:451`) — cheaper than the argument.
**F3 survives, low-medium severity.**

**QA → F2.** "Which current callback aborts? If none, this is a test you
want, not a defect you have." QA to itself: correct that no live abort was
found; the ballot is on the *contract*, because the job's header comment
promises the marker survives exactly this class of failure and the code
promises it only for missing tables. The five-word fix (`destroy` →
`destroy!`) is cheaper than the paragraph it earns. **F2 survives as a
robustness boundary.**

**Maintainer → F4.** "The digest job exists; wire it, don't build a second
one." Accepted — the boundary as written targets the existing
`queue_failure_digest_job`, and F4's size drops to a flag column plus one
digest line.

**Architect, on the tree it read.** The second-level engine nesting
(`engines/marketplace/engines/takeaway`) is the one structure that made this
seat pause; it resolves clean — takeaway's tables live in brgen's single
migration stream per the shared-engine law (`__shared/lib/shared/engine.rb`
forbids engine migration paths; `RAILS/MAP.md:15`), its locales, routes and
gemspec follow the house pattern, and no cross-tenant write was found in the
checked surfaces. No finding; recorded so the pause is on the ledger.

---

## Part 4 — Ballots

Decisions from `MASTER/data/receipt_schema.yml` (`KEEP`, `REJECT`,
`INCONCLUSIVE`). Evidence class: `none` for every ballot — source reads at
`4bb7dec2`, no runtime observation.

| finding | decision | reason |
| --- | --- | --- |
| F1 Vipps Recurring has no merchant stop path; purge list silent on money rows | **KEEP** | Codepoints verified; conditional on landing before first production agreement, not blocking on dormancy |
| F2 brgen purge can clear its marker while rows survive (`&.destroy`, silent skip) | **KEEP** | Latent, contract-shaped, five-word core fix; amber is the in-repo precedent |
| F3 Expired location pings retained indefinitely | **KEEP** | Retention defect, not access defect; house sweep precedent exists; trivial boundary |
| F4 Takeaway refund failures invisible to operators | **KEEP** | Small, wires into an existing digest; money-owed deserves a reader |
| F5 Temporary DNSSEC admission has no review date | **KEEP** | One-line governance ratchet |
| F6 Stale claims line in INDEX | **RECORD** (no ballot) | Another session's boundary; not edited by this critique |

**Rejected candidates, recorded on codepoint evidence** (kept so the next
session inherits the check):

- "amber account deletion is unreachable" — **REJECT.**
  `__shared/config/routes/auth.rb` draws `account/delete` and the
  `resource :account` block; amber draws it at `amber/config/routes.rb:24`,
  brgen at `brgen/config/routes.rb:84-85`. The phantom came from grepping
  routes for "settings" instead of reading the draw.
- "erased sellers' listings stay publicly buyable" — **REJECT.**
  `Marketplace::Store.publicly_visible` joins the owner's deletion columns
  (`store.rb:39`); `Marketplace::Listing.publicly_visible` does the same
  (`listing.rb:149`).
- "the dating verification selfie survives the purge" — **REJECT.**
  `Dating::Profile has_many :verifications, dependent: :destroy`
  (`profile.rb:13`) and `has_one_attached :selfie` on
  `Dating::Verification` (`verification.rb:16`) purges with the profile the
  DESTROY list already names.
- "WearsWellWith's brute-force scan is a scale hazard" — **REJECT as
  built.** The file documents the decision and its reason
  (`wears_well_with.rb:5-13`); an index would hide which items were
  compared.
- "link previews and embed resolution are SSRF surfaces" — **REJECT.**
  `LinkPreviewFetchJob` resolves once at the connect address with an explicit
  rebinding-window comment and HTTPS-only
  (`messenger/app/jobs/link_preview_fetch_job.rb:33-36`); the whyp resolver
  pins its endpoint, allowlists source hosts and caps bytes
  (`radio/playlist/app/services/playlist/whyp_embed_resolver.rb:17-21`).
- "the Vipps webhook auth comparison is timing-unsafe" — **REJECT.**
  Digest-then-`secure_compare` is length-safe and constant-time
  (`webhooks/vipps_controller.rb:35-43`).

**INCONCLUSIVE (runtime-only, honest):** end-to-end Vipps charge/settle
behavior on staging; `EndSubscriptionsJob` against live Stripe; the
`PathCrossing.for_user` OR-query's index behavior at city scale (user_a and
user_b carry separate indexes; SQLite's plan was not measured and no claim is
made).

---

## Part 5 — Required actions, in landing order

1. **amber:** `VippsAdapter.stop_agreement` + Vipps leg in the deletion path
   beside `EndSubscriptionsJob`; purge-list entries for the four money rows,
   each with a written destroy-or-keep decision — F1.
2. **brgen:** purge job failure semantics — `destroy!`, raise-or-record on
   the message-metadata pass, abort test — F2.
3. **brgen:** nightly `Dating::LocationPing` expiry sweep — F3.
4. **brgen:** refund-failure counter into `queue_failure_digest_job` — F4.
5. **RAILS:** `review_by:` on `temporary_unsigned_delegations` or its horizon
   entry — F5.
6. **RAILS ledger:** clear F6's stale claim when its owning session is
   visibly finished.

Each is one reviewable boundary with its own per-app receipt, per `MAP.md`
and the existing fix-mission shape. None requires rethinking a law; F1 is
the only one with a sequencing condition attached.

---

## Part 6 — Verdict and limitations

**Verdict.** All three subjects pass this critique with conditions. brgen's
verticals read like a fleet through many prior passes: the money paths
(kroner fields, fail-closed payouts, return-window holds), the SSRF surfaces,
the rate-limit naming, and the erased-seller visibility rules are all landed
and documented at the codepoint. amber's `UserPurgeJob` is the single most
careful erasure artifact in the repository, and `WearsWellWith` is a model of
documented right-sizing. What remains is not depth but *closure*: a billing
adapter built without its exit, an erasure job whose failure philosophy is
half-landed, a TTL that hides but does not delete, a refund loop nobody
reads, and a "temporary" list with no reader appointed to end it.

**Limitations.** One model played every seat; no independent ballots were
taken and no provider quorum was convened — this ledger is an advisory
critique under the manual-simulation method its header states, not a roster
run. Evidence class is `none` throughout: no rendered capture, no sandbox
probe, no suite receipt was taken this session, and the tree moved under the
read (head `4bb7dec2` at open). File reads were targeted, not whole-tree:
surfaces outside Part 1's list were not seen and make no claims here. amber
has no reachable host from this sandbox, so its sections are source-only.
Law IDs are deliberately uncited — none were re-verified this session and
none are invented.
