# STUDIO — proposals, 2026-12

Status: PROPOSAL. Nothing here changes rendered output, provider calls,
budgets, consent gates or publication rules. No new dependency is added.
Admitted items must pass MASTER's `SMALLEST_EFFECTIVE_CHANGE` and the
STUDIO-specific preservation that renders, source photographs, datasets
and private weights stay local and append-only.

Scope: `dilla/`, `lora/`, `postpro/` and `replicate/`. The `replicate/`
runtime is the shared surface for the others.

## 1. Provenance sidecar schema has one owner

Observation: `TODO.md` lists `studio_provenance` as partial. Dilla writes
`dilla.provenance.json`; LoRA writes `.mp4.json` receipts; Postpro writes
graded siblings. The sidecar shapes are not published side-by-side.

Proposal: `STUDIO/replicate/data/sidecar_schema.yml` defines the common
fields (`source_sha256`, `output_sha256`, `generator`, `generator_version`,
`model`, `prediction_id`, `cost_estimate`, `cost_actual_status`,
`consent_record_sha256`, `likeness_review_status`) and the per-generator
extensions. Readers consume it; writers assert against it. No change to
existing sidecars that already conform; non-conforming writers emit
`PARTIAL` sidecars rather than silently omit fields.

## 2. Consent-gate dry run

Observation: `lora/consent.rb` enforces subject-permission and source-rights
evidence per action. A new contributor cannot see what the gate would say
without starting a render.

Proposal: `ruby STUDIO/replicate/bin/studio consent check --subject <name> --action render_still`
reports, read-only, which evidence is present, which is missing and which
is stale. No provider call, no file write. Matches the existing
`quality --json` read-only pattern on the LoRA side.

## 3. MiniMax H3 budget is a public number

Observation: the README states a $1 per-call and $5 per-run MiniMax H3
video reservation, lowerable by `STUDIO_VIDEO_CALL_CAP_USD` /
`STUDIO_VIDEO_BUDGET_USD`, never raiseable. The constant lives in code.

Proposal: `STUDIO/replicate/data/budgets.yml` publishes the ceilings and
the 50%-promotion window (through December 31, 2026), with an explicit
`list_price_resumes: 2027-01-01` field. The runtime reads the YAML. The
CLI reports both the configured and ceiling values before any paid call,
unchanged behaviour. Supports `EVIDENCE_BEFORE_CLAIM`.

## 4. Vendor pinning check for Tone.js and Swiper

Observation: `dilla/rg69/rg69.html` loads vendored Tone.js 14.8.49 inline;
`lora/selfies/` loads a pinned Swiper. A silent swap would be caught only
by a visual review.

Proposal: `STUDIO/replicate/test/vendor_pin_test.rb` asserts the SHA-256
and the version string parsed from each vendored file's header. Mismatch
is FAIL; upgrade is an explicit PR that updates both the file and the
assertion. No change to the vendored content.

## 5. Append-only guarantee is explicit at the filesystem

Observation: "Generated output is append-only. A new run never replaces
or deletes an earlier still, film, sidecar, source photograph, dataset,
weight or model manifest." This is enforced by code paths today.

Proposal: `lora/` and `replicate/output/` directories carry a
`.append-only.marker` file read by a pre-flight check. Any renderer about
to write where a file already exists refuses unless the pre-flight sees
the marker and a per-run `--new-generation-suffix`. Not a chattr(2)
equivalent on OpenBSD; a documented discipline the runtime verifies.

## 6. Replicate client failure taxonomy

Observation: `Studio::ReplicateClient` raises explicit provider errors.
The exact taxonomy is implicit from usage sites.

Proposal: `STUDIO/replicate/errors.md` enumerates every raised class with
retry semantics (`retryable | fatal | consent_blocked | budget_blocked`).
Readers of the CLI see the same labels in logs. No change to the error
hierarchy if it already matches.

## 7. Candidate-render comparison report format

Observation: `lora/review.rb --candidate --profile <name>` renders three
private candidates. A reviewer compares them manually at full size.

Proposal: `review.rb` writes a review-sheet manifest
`lora/<subject>/review/<date>/manifest.yml` with each candidate's
profile name, seed, model version, holdout set reference and the private
notes field for the reviewer. The sheet remains local, owner-only, and
never uploads. This supports the README's rule that candidate comparison
"profiles are controlled starting points, not quality rankings".

## 8. Dilla-bed integration contract for films

Observation: film renders lay the dilla bed under the cut; provider native
audio is off. The contract between the LoRA renderer and the Dilla engine
is prose.

Proposal: `STUDIO/dilla/contracts/bed.rb` (interface-only, no new logic)
declares `Dilla::Bed.render(duration_s:, seed:) -> {wav_path:, sha256:}`
with the existing implementation as its first conformant provider.
Callers depend on the contract; the underlying renderer is unchanged.

## Review guidance

- No proposal uploads anything new, changes budgets upward, or widens
  consent. All stay local or read-only.
- Admit items individually. Each admitted change should carry its own
  Dilla or LoRA test fixture as evidence.
- Generated media remain private. The gallery's publication-gated
  behaviour is not modified by any item above.
