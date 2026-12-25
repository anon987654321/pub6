# RAILS /fix relay sweep, goal-first round — 2026-12-25

- Kind: disposition ledger by the attended session (one model, `relay:claude-sonnet-5-5`; distinct_models 1). Advisory, not independent deliberation.
- Method: `/fix RAILS` through the attended relay, judged by goals first (see `rails_goal_and_feature_council_20261225.md`), then by file. About 35 of roughly 250 chunks reviewed; roughly one in three produced a repair.
- Base: `f7ac5a3d`. Landed repairs below are on `main`; the last release (amber, brgen, bsdports, master) carries all of them.

## Repairs landed

| Commit | Defect | Repair |
| --- | --- | --- |
| `c8069e89` | Partner links raised under strict loading; a link preview credited a click | `includes(program: :store)`; click recorded only when the request is not passive |
| `c8069e89` | Abandoned-cart reminder could mail a buyer twice | Claim the row first with a single `update_all`; release the claim if delivery fails |
| `ec8ae428` | Payout errors rescued as a blanket `ArgumentError`; moderator removal audited when nothing changed | `PayoutNotPendingError`; audit only on a saved role change |
| `ccb60f01` | A rejected or paid conversion could be approved again; `approve_ripe!` always returned 0 | Transition guards; the method returns its count |
| `ad99987b` | A price above the 4-byte column passed validation and raised on save; an order policy let nil match nil | `MAX_ORE` bound returns `:invalid`; policy fails closed with no user |
| `9ce0682d` | One order that raised in `ConfirmReceiptJob` stalled every payout behind it | Per-order rescue with a logged id; same guard on `RefundReturnsJob` (redundant there, harmless) |

## Reviewed and sound, no edit

- Path crossings: ping rounded to about 110 m and expired after five minutes; a stored crossing keeps a midpoint at about 1 km. Consent, verification and blocks checked on both sides, inside the profile lock.
- Marketplace ranking: four weighted parts, no paid or sponsored input.
- Checkout: every lookup scoped to the buyer; provider redirect checked against owned hosts.
- Takeaway: role-based authorization, fail closed, legal transitions only.
- Messenger: the dynamic scope call reads a frozen table, never a parameter.
- Payments: Dintero signature and Stripe idempotency keys fail closed.

## Open

- **Dating identity bypass.** `DATING_IDENTITY_BYPASS=demo` with no identity provider turns the verification gate off, with no production guard. Needs the operator's decision: refuse it in production?
- **Stripe transfer retry** after the 24-hour idempotency window could duplicate; look up `transfer_group` first.
- **`SyntheticContent` and `CommunityTwinMerge`** match by name or address; provenance by `admin@` is spoofable. A seed-marker column would fix it.
- **Play counts** can be inflated by new guest sessions; no rate limit on listens.
- **Link preview job** is enqueued inside the message transaction; use `enqueue_after_transaction_commit`.
- **Money columns** are 4-byte (cap about NOK 21 million); bigint lifts it. Held: a rebuild of 25 columns on live SQLite for no real gain.
- **Failed refunds** are logged and not recorded on the return, so an operator cannot list a stuck refund.
- Smaller: `activity_event.rb:112` swallows errors; `postpro_job` calls `public_send(attachment_name)`; crosspost answers differ for existing and missing private communities (product decision).

## Withdrawn

- "Backups never leave the machine": a daily pull to this Mac already runs (`no.brgen.pub4-dr`).
- bsdports' Arial and Nerd Font stack as a defect: it is bsdports' own declared stack.
- A newsletter-job per-recipient retry: each job mails one subscriber, so the double mail cannot occur. Reverted.

## Coverage

Chunks marked "scanned" were read by tool with a risk lens, not line by line: eight of eleven dating controllers, fourteen of sixteen marketplace controllers, five of six ranking services, seven of nine takeaway controllers, and `messages_controller.rb`, `group_members_controller.rb` and `invites_controller.rb` in messenger. Do not count those as full reads.

## Follow-up, same day

Landed in `425959ef` and `3169c661`, released with brgen at `3169c661` (one migration applied): the dating demo bypass refused in production; link previews enqueued after commit; `PostproJob` reads only declared attachments; listens rate-limited by address; the activity feed logs skipped subject types; a Stripe payout retry finds its existing transfer by group and payout id; failed return refunds counted on the return and named in the daily digest; a takeaway tip capped at NOK 5,000.

Correction: mixed-currency baskets were never unchecked. `checkouts_controller.rb:126` already refuses them. A model-level check was added as a second line of defence.

Still open: `SyntheticContent` and `CommunityTwinMerge` provenance (needs a seed marker stamped by every seeder, plus a backfill); the bigint money columns; the amber type scale, which needs a render review.
