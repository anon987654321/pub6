# BIZ release gate (lightweight checklist)

This is a human + agent checklist, not a second source of truth.
The authoritative contracts remain:

- MASTER constitution + laws
- BIZ/README.md (evidence register, folder law, typographic contract)
- `bp_check.mjs` (MASTER Law scan + arithmetic + bob2 vocabulary)

## When to use

Run before any draft is promoted to a published HTML/PDF pair, and before any funding application is prepared from a BIZ plan.

## Draft → published checklist

- [ ] Evidence register exists in the working source and every material claim has a row.
- [ ] No row that the plan treats as settled is still `NOT_CHECKED` without an explicit residual-risk note.
- [ ] Customer-insight minimum met (3–5 concrete, dated insights or stronger: paid pilots). Recorded in the register.
- [ ] Three Norwegian budgets present and arithmetic passes `bp_check.mjs`.
- [ ] Risk matrix ties each mitigation to an existing budget line, partner or architectural decision already in the plan.
- [ ] Innovasjon Norge (or other scheme) eligibility, eligible costs, matching funds and state-aid limits re-checked against the live service page on the day of application. Date recorded.
- [ ] Bob2 typographic contract and MASTER Law scan pass.
- [ ] Full-page raster audit of every PDF page performed and accepted by a human.
- [ ] Prior published pair (if any) preserved before overwrite.
- [ ] `bp_index.mjs` regenerates a clean portfolio index.

## Funding-application extra gate

- [ ] Applicant identity and legal form match the scheme rules (typically AS < 5 years).
- [ ] Financing table distinguishes verified facts, attributed claims, assumptions and projections.
- [ ] Explicit Innovasjon Norge row (if any) is the only figure treated as a grant request; total project capital is not treated as a grant request.
- [ ] No claim of eligibility, award or independent verification is made in the published plan itself.

Status of this checklist file: living aid. It does not replace the constitution or the automated checks.
