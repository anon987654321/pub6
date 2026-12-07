# MASTER — proposals, 2026-12

Status: PROPOSAL. Items 3 and 7 now exist as `master law --diff REF` and
`master sandbox --json`; the rest are unimplemented, unmeasured and unverified.
Each entry below is a suggestion for later Law-gated admission through the
normal `/fix` and operator-approval flow. These are not completions, and
`TODO.md` is not updated by this document alone.

Authority: this proposal sits under `MASTER/constitution.yml` and inherits
its absolute rules. Any admitted item must pass `SMALLEST_EFFECTIVE_CHANGE`,
`PRESERVE_FIRST`, `EVIDENCE_BEFORE_CLAIM` and `SCOPE_IS_CONTRACT` on its own.

## 1. Receipt schema lives beside the constitution

Observation: `TODO.md` lists several /fix transition supervision items that
depend on a stable phase-receipt shape, but the receipt's canonical schema is
implicit in the code. A reviewer cannot read it as a contract without walking
`MASTER/lib/master/`.

Proposal: publish `MASTER/data/receipt_schema.yml` as the single owner of
receipt field names, status enums and required evidence per phase. The runtime
reads it; tests assert against it; the generator for native agent entry files
links to it. No second source of truth is created; the existing writers become
its consumers. This supports `ONE_OWNER` and `DOCUMENTATION_COMPLETENESS`.

Non-goals: the proposal does not change what a receipt contains today. The
schema records current reality first; evolution happens through later PRs
with before/after diffs and migration notes.

## 2. Measurement for the "review" boundary

Observation: the constitution already distinguishes `measurement`, `inference`,
`proposal` and `verified delivery`. The council and /fix receipts record role
labels but, per the README, "neither labels nor separate histories attest to
model weights, local execution or rendered and listening evidence".

Proposal: add a small, append-only `MASTER/data/review_evidence_classes.yml`
enumerating the evidence classes a reviewer may cite (rendered PNG hash,
listening annotation, independent operator sign-off, …) and require council
receipts to tag each KEEP/REJECT ballot with one of them. Ballots without a
class remain valid but are reported as `inconclusive_evidence_class`.
This keeps the honest-reporting posture explicit rather than implied.

## 3. Constitution diff rendering for operators

Observation: `constitution.yml` is YAML with long prose values. A human
reviewer inspecting a PR that touches a law sees the YAML diff, not the law
boundaries.

Proposal: `ruby MASTER/bin/master constitution diff --base <ref>` renders
law-by-law unified diffs (one hunk per law id, UPPER_SNAKE) with a stable
ordering. Read-only. No change to publication rules. Useful for the
"review before publication" step the README already requires.

## 4. Native agent entry parity check

Observation: generated agent entry files (`CLAUDE.md`, `GEMINI.md`, `GLM.md`,
`QWEN.md`, `AGENTS.md`) must remain in sync with the constitution. The
pre-commit hook covers staged files; CI does not.

Proposal: add an `agent_contracts_parity` CI check that fails when any
generated entry lacks the current Git blob fingerprint of
`constitution.yml`. Existing authority is unchanged; the check only
reports the drift the hook already prevents locally.

## 5. Explicit test corpus manifest

Observation: `MASTER/test/` holds the suite but the surface contract — which
tests are closing-review candidates vs. unit, which require Chrome, which
require Ollama — is implicit. New contributors (and the /fix pass) cannot
plan without reading each file.

Proposal: `MASTER/test/manifest.yml` enumerates every test file with its
required-capabilities tag (`chrome`, `ollama`, `vips`, `libressl`, `none`).
The runner reads it; absent capabilities skip with `INCONCLUSIVE`, matching
the constitution's status vocabulary. No test behaviour changes.

## 6. Record provenance for law-corpus citations

Observation: `MASTER/REFERENCE.yml` cites classic engineering and prose
references. The README notes the mapping is "a thematic synthesis, not a
verified rule-by-rule edition concordance". That nuance is easy to lose.

Proposal: each citation entry carries an explicit
`evidence_class: thematic_synthesis | verified_quote | paraphrase` field,
and the renderer in `bin/master` labels it. This prevents a reader from
promoting a thematic synthesis into an apparent direct quotation.

## 7. SANDBOX_BOOTSTRAP machine-readable report

Observation: `ruby bin/master sandbox` prints human-readable deviations when
LibreSSL, libvips or Ruby cannot meet the contract. CI and other automation
cannot consume that text.

Proposal: `--json` emits a stable report: `os`, `ruby_version`,
`loaded_openssl_library_version`, `vips_version`, `vm23_guard_tripped` and a
list of `deviations: [{rule, observed, expected}]`. Human output is unchanged
by default. This supports `TRUTHFUL_STATUS` by making missing evidence
visible to upstream callers.

## Review guidance

- Reject any item that cannot be shown to shrink or clarify an existing
  contract. New machinery is not a goal.
- Admit items individually, each with its own before/after diff and
  evidence receipt.
- These proposals are advisory; they do not grant publication authority
  nor exempt any change from the constitution's absolute rules.
