# BIZ backlog

Baseline: [`4dc75b0`](https://github.com/anon987654321/pub6/commit/4dc75b06d86b7873b548b9a19de10306babb4d23), 2026-12-13. Governed by [MASTER constitution](../MASTER/constitution.yml). This file owns the BIZ entries moved from the [original execution index](https://github.com/anon987654321/pub6/blob/4dc75b06d86b7873b548b9a19de10306babb4d23/MASTER/TODO.md); [MASTER/TODO.md](../MASTER/TODO.md) retains cross-tree orchestration, historical receipts and the complete cosmetic inventory. Existing source and feature ledgers remain authoritative. Open items may be partial, evidence-only, blocked or awaiting a decision. No new runtime test or deployment is claimed here.

## Current priorities

Current source review: `0b6f6157` on `main`, 2026-12-18. Offline on hosted Linux, Ruby 3.4.13: `ruby BIZ/verify.rb` PASS on all 8 document pairs and `--compare` PASS with lexical overlap recorded for the three plans (2110–2500 matched words per pair); `BizVerify` now also verifies the propulsion claim register structurally and resolves all 3 claim sources in this checkout (`claim register: 3 claims; adversarial findings retained; sources resolve`), with nine failure variants covered in MASTER/test/test_biz_verify.rb; `check BIZ` INCONCLUSIVE, 0 findings, 8 unmeasured binaries. Historical baseline and receipts below retain their original scope. No visual, financial or scientific acceptance is established by this source review.

1. PR [#81](https://github.com/anon987654321/pub6/pull/81) is merged, including budget-parser fixes. The space-ship budget tables landed at `4dc75b0`; recheck every HTML/PDF pair, result and liquidity periods, allocation/funding totals, currency and units. The forecast is not verified revenue or approved funding.
2. Review the four current plans: [Fetat](fetat.html), [parametric shoes](parametric_shoes.html), [self-constructing hospital](self_constructing_hospital.html) and [self-constructing space ship](self_constructing_space_ship.html). Check assumptions, customer and partner need, evidence, finance, legal scope, regulatory gates and stop conditions. No funding submission, experimental authorization or spend follows from this backlog.
3. Run the existing [verify.rb](verify.rb) on all document and template pairs; review HTML and printed PDF visually and for accessibility, text extraction, order, numbers and source parity. Lexical overlap is not visual or semantic proof. Keep both editions coherent and preserve legal and financial meaning.
4. Qualify separate document family profiles under [__templates](__templates/); use the existing verifier and owner rather than a parallel build registry. Preserve template evidence and historical claims. Apply cosmetic inventory 281–300 and relevant editorial work to actual printed output.
5. Reconcile [propulsion_claims.json](propulsion_claims.json) and working-source provenance. Separate hypothesis, consistency, observation, replication and qualified acceptance; retain contrary/null results. Do not claim demonstrated propulsion, medical benefit or manufacturing readiness without independent evidence. Obtain appropriate scientific/legal/financial review.

At `8a14f414`, `ruby BIZ/verify.rb` exited 0 for all eight HTML/PDF pairs. It checked financing, allocation, result and liquidity arithmetic for the parametric shoes, hospital and space ship plans. Printed layout, accessibility, semantic parity and funding assumptions still need review.

## Historical proposal acceptance

These are migrated open acceptance entries; the detailed historical proposal descriptions and receipts remain in MASTER/TODO.md.

- [ ] Complete the still-unproved parts of #34 in the existing BIZ research, source, build and verification owners.

## Implementation and acceptance

Migrated open implementation and evidence requirements.

- [ ] Verify BIZ document-specific composition, print output and accessibility.

## Research and feasibility

Existing research requirements, not experimental or spending authorization.

- [ ] Investigate established non-chemical momentum exchange separately from speculative metric, vacuum and reactionless claims. Require conservation-law accounting, unresolved-physics disclosure and independent review; no asserted thrust, transmedium capability or flight readiness without evidence.

  Electric propulsion transfers momentum to expelled propellant and draws energy from the electrical power supply. Solar sails exchange momentum with sunlight, and electrodynamic tethers interact with their orbital environment. Evaluate each concept against its actual momentum exchange and operating environment. The claim register records an EMDrive null result, with independent review still open. [NASA in-space propulsion survey](https://www.nasa.gov/smallsat-institute/sst-soa/in-space_propulsion/)

- [ ] Research benign physical embodiment, materials qualification, digital twins, process traceability and non-flight prototypes, with explicit interface, energy, environmental and safety constraints. Compare conventional manufacture with additive processes; no claim of complete self-replication.

- [ ] Scope BIZ feasibility and business case by customer need, qualified partners, regulatory/safety review, costs, stop conditions and evidence gates. No hardware procurement, powered flight, deep-water operation or funding submission is authorized by this entry.

## Convergence and evidence

Migrated workstream entries retain their identifiers and historical wording. Reconcile them against live owners; an entry is not proof of a defect.

- [ ] `biz_document_family_pipeline` — Distinct business plan, funding, legal, corporate and financial document profiles publish as coherent HTML/PDF pairs

## Operator-dependent acceptance

These require the named environment, evidence or operator decision; do not manufacture acceptance.

- [ ] `biz_template_preserve_first` — material

### Offline print and narrow-screen review, 20 December 2026

[68494ce](https://github.com/anon987654321/pub6/commit/68494ce18462de7fb53eed23980319916f0d5cc6) corrected horizontal overflow in the shoes, hospital and spacecraft plans. At 390 px the pages had measured 446, 444 and 429 px. Chromium 156 with external requests blocked found no page overflow at 320, 360, 375, 390, 412, 430, 640, 768, 769, 1024 or 1280 px after the change.

Regenerated all eight tagged PDFs locally from the HTML with CSS page sizes. The three edited plans retained identical before/after `pdftotext -layout` output. `ruby BIZ/verify.rb --compare` passed eight pairs. Verifier tests passed 26 cases and 162 assertions. Remote fonts, visual reading order, screen-reader navigation, editorial and financial acceptance remain open. No PDF was committed.
