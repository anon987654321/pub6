# BIZ — proposals, 2026-12

Status: PROPOSAL. Nothing here publishes a new plan, submits a funding
application or changes an existing document's claims. The portfolio in
`index.html` is unmodified by this file. Admitted items must pass MASTER's
`SMALLEST_EFFECTIVE_CHANGE`, `EVIDENCE_BEFORE_CLAIM` and `TRUTHFUL_STATUS`.
"Publication does not mean a proposal has been approved, funded or
independently verified" (`BIZ/README.md`). These proposals do not change that.

Scope: the document studio — business models and plans, funding applications,
legal and governance documents, financial reports — plus `__templates/`,
`tools/` and the research workstreams. The evidence register is the line
that separates a working source from a submittable deliverable.

## 1. Evidence register has a machine-readable shape

Observation: every legal instrument and material funding proposal "must
carry an evidence register in its existing working source" (README).
The register is prose today; a reviewer cannot programmatically assert
coverage per material claim.

Proposal: `BIZ/__templates/evidence_register.schema.yml` defines the
canonical shape: each entry has `claim_id`, `claim_text`, `source`,
`source_date`, `evidence_class` (one of `verified_fact`, `attributed_claim`,
`assumption`, `projection`), and `uncertainty`. The build pipeline
(`__templates/bp_build.mjs`, `bp_verify.rb`) reads it. Documents without
the register continue to render; they are flagged `evidence_register_missing`
in the publication gate, matching the existing draft/publication split.

## 2. Funding-row integrity check

Observation: "The funding summary reads only the explicit `Innovasjon Norge`
row in each financing table. It does not treat total project capital,
political fundraising targets or bank-licence capital as grant requests."
A reviewer relies on prose to trust this.

Proposal: `BIZ/tools/funding_rows_check.rb` scans each plan's financing
table and asserts that only rows explicitly labelled `Innovasjon Norge`
feed the grant-request summary. Any table whose label set drifts fails the
check with a human-readable diff. No change to current plans that already
conform.

## 3. Reconcile every amount to one source-of-truth model

Observation: financial and analytical reports "reconcile every amount to
one traceable source-of-truth model" (README). The reconciliation is
authored per plan; a reader sees the result, not the trace.

Proposal: each plan declares `financial_model: path/to/model.yml` in its
front matter. `bp_verify.rb` recomputes totals from the model and asserts
that every amount shown in the HTML/PDF matches to the rounded unit.
Plans without a model emit `financial_model_absent` and remain draft.
Currency, units and periods come from the model, never from the prose.

## 4. Draft vs. published is one gate, not three

Observation: "Draft plans remain source-only until their rendered HTML/PDF
pairs pass the full release gate" is stated in the README, and separately
in the SYRE, Ragnhild, pub.healthcare, Bergen Selvstyreparti and Fremtidens
helse-OS prose. Five places can disagree.

Proposal: `BIZ/__templates/publication_gate.yml` lists the required checks
(build PASS, print PASS, arithmetic PASS, evidence register PASS,
page-by-page visual review PASS) and the per-plan status table lives in
`BIZ/PUBLICATION_STATUS.yml`. Documents and READMEs reference the status
table; they do not restate it.

## 5. Legal instrument template is explicit about not being legal advice

Observation: the README states "A qualified lawyer must review legal
instruments before execution. Automated checks do not establish legal
validity and these documents are not represented as legal advice."

Proposal: `BIZ/__templates/legal/legal_header.html` prepends a standard
non-advice banner to every rendered legal document, printed on page one
and in the running footer. Banner text is reviewed and versioned in
`__templates/legal/CHANGELOG.md`. Documents that already carry equivalent
language keep theirs; the template adds the banner only when absent.

## 6. Historical sources are labelled in the index

Observation: SPEIS and Fremtidens NATO-våpen are historical sources for
NORDVAKT; Norwegian Hedge is a historical quant-fund concept, not the
current consumer-bank plan. `index.html` shows them to a reader.

Proposal: `index.html`'s build adds a visible `historical` badge to each
entry whose front matter declares `status: historical`. Badge text and
style are additive; existing plans not marked historical are unchanged.
This supports the README's distinction without renaming or deleting past
work.

## 7. Aerospace research workstream carries its own boundary

Observation: the research note explicitly states "STUDIO supplies generic
CAD, modeling and fabrication tools only; aerospace requirements,
engineering decisions, risks, funding, partners and programme records
remain in BIZ."

Proposal: `BIZ/research/aerospace-additive-manufacturing/CONTRACT.md`
publishes the boundary the README asserts: what BIZ owns, what STUDIO
supplies, what evidence is required before any claim moves from
exploratory to published. Read-only; no new programme is declared.

## 8. Renderer parity for drafts and published pairs

Observation: `bob2` renders the published series. Drafts are source-only
until their rendered pair passes. The template split is implicit.

Proposal: `BIZ/__templates/renderer_contract.md` records which template
each document class uses (`bob2` for business plans, a to-be-named legal
template for legal instruments, a report template for financial reports),
and `bp_build.mjs` asserts the declared template matches the rendered
one. This surfaces template drift during review rather than at publication.

## Review guidance

- No proposal above submits, promises or grants anything. The portfolio
  remains a document studio; publication is not approval.
- Admit items individually. Each change to a template or check should
  be rendered against one existing plan (preferably the smallest) as
  proof of continuity before it applies to the series.
- Historical sources keep their provenance; they are not rewritten to
  match current framings.
