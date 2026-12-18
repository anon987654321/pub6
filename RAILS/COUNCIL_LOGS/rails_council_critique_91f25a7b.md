# MASTER /fix council critique — RAILS

- Date: 2026-12-18 (session run by the operator's assistant LLM)
- Head under review: `91f25a7b` (`rails: the /fix council critique at e43854fc`)
- Constitution: v1.6.12; `ruby MASTER/bin/master check RAILS` at this head reports **0 findings; 3,415 measured, 422 unmeasured (419 binary, 3 oversized), 0 intentional fixtures — INCONCLUSIVE** (exit 2; binaries cannot enter text detectors). Detector precedent matches the e15dbef8 session (0 findings, honest INCONCLUSIVE).
- Provenance: single-model advisory critique by hand under the constitution, not MASTER's mission pipeline. `distinct_models` is 1; no relay seat, no ledger receipt. Every area below was written by one model and is not independent agreement between weights. Per the AGENTS.md single-model convention: one frame, one advisory review with area labels.
- Method: source inspection of the delta `e15dbef8..91f25a7b`, blob-hash duplicate census, directory byte accounting, and the offline detector run above. No browser, no Rails bundle, no rendered capture in this lane; rendered surfaces stay INCONCLUSIVE.

## The delta under review (e15dbef8 → 91f25a7b)

Fifteen commits: affiliate feed slots from persisted inventory (6b2538fb), catalogue health matching the read path (b90c8868), STUDIO placeholder fallback (37c5323e), referral invitation-view fix (658d0c19), the Current-pointer cleanup (b7ba9061), PWA reproducible builds (235424ce), terminal editing (121d717d), seller-only capture authorization (7ac520e7), plus test, ledger and prompt-hygiene commits.

## Advisory review, by area

**Ownership.** `Shared::AffiliatePlaceholders` is single-owned in `__shared/app/services`; brgen's `Brgen::AffiliatePlaceholders` adds a product-local electronics catalogue and delegates the fashion capsule to the shared one — two catalogues, two owners, called from `brgen/db/seeds.rb:556` and its test. Correct under ONE_OWNER; no action. Watch item: `sso_controller.rb` remains byte-identical (blob `1addc5f9`) between brgen and bsdports; the full-roster ruling at e15dbef8 (per-app copies are the design) still stands, and this census adds no new exception.

**Data.** The placeholder trust boundary is the `placeholder: true` flag, and both seed paths write it unconditionally through `upsert_from_feed!` (upsert semantics — re-seeding is idempotent, verified in `Shared::AffiliatePlaceholders.seed!` and the brgen module). `Shared::AffiliateProduct.real` excludes them from payable inventory, and b90c8868 makes health count only tracked TradeDoubler rows in the current market, so an empty tracked catalogue can no longer report healthy while the feed renders placeholders. Consistent read path; no finding.

**Security / ethics.** Placeholder `click_url`s point at merchants' own storefronts, not fabricated tracking deep links — the invented-link hazard is named and avoided in both catalogue modules. The 37c5323e image assets are plain webp renders with no tracking parameters. The flag that separates demo from payable inventory is enforced at one model gate. No new trust boundary opened.

**Testing.** The referral fix (658d0c19) is a real regression repaired at the right seam: a private `count_visit(route)` shadowed the shared `count_visit` after-action, so every invitation page raised ArgumentError. Tests extended in the same commit (`referral_funnel_test.rb`, routing test). 794e082f covers the TradeDoubler product path. Evidence gap: no contract here covers "seeds twice → same row count" for the placeholder upserts; one focused test would close it.

**Visuals.** Nine affiliate renders copied into `__shared/app/assets/images/affiliate/`. Provenance (whether produced via libvips/ruby-vips, per VIPS_FIRST) is not measurable in this lane — label it as an unverified claim, not an accusation. The rendered deals feed, its reduced-motion states and the new placeholder notice were not crawled: INCONCLUSIVE until a `master capture` lane runs.

## /fix mechanics observed (for the record)

This session also re-verified the /fix machinery by reading it against the running binary: `Fix.execute` scopes through git (arguments → uncommitted changes → constitutional core), refuses untracked files, and `admit` removes fixtures and deleted paths before any model sees scope. Each pass repairs owner units, rescans, then `critique_pass` runs `Council.review_patch` over the actual pass diff (`required: true`) plus perceptual review of touched surfaces; a recorded rejection feeds back as `@council_feedback` and a plateau over unchanged bytes with unresolved objections ends INCONCLUSIVE rather than polling the council twice for unchanged work (`close_plateau`). Plateau requires measured equality, a PASS verdict, the cosmetic pass, and no outstanding findings; cycles (a repeated measured state) end the run as a report, not a loop. `master check` is the same Scan with no model and no writes — which is what this session used.

## Required actions

None that alter source in this session. One focused follow-up: the placeholder re-seed idempotency contract named under Testing.

## Status

PASS for ownership, data and security concerns at the reviewed evidence; INCONCLUSIVE for rendered surfaces, placeholder image provenance and the missing re-seed contract. No code changes; the log is the deliverable. The operator's radical-simplification sweep is recorded separately in `SWEEP.md` at the repository root and is a proposal only — this critique did not execute it and endorses only its admission process, not its deletions.
