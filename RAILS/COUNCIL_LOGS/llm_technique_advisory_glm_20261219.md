# The operator's technique inventory, dispositioned against MASTER

Written 2026-12-19, as the claimed advisory-landing session over RAILS at
`606f3d70`. The frame appears once, per the single-model convention: the
operator relayed a research inventory from an external assistant session that
proposes twenty named capabilities for MASTER, drawn from twelve projects
(OpenClaw, Hermes, OpenCode, OpenHands, Pi, Browser Use, Aider, DSPy, GEPA,
OpenEvolve, Letta, LangGraph) and six papers. This ledger reads each capability
against MASTER as it exists and dispositions it. It is one model's structured
review with area labels, not independent evidence; a roster would add length,
not weight.

Evidence discipline first, and it applies to the inventory itself: no external
project source and no cited paper was opened this session, so star counts,
benchmark deltas and paper results are recorded as unverified citations. The
rule the repo already keeps (`MASTER/data/review_evidence_classes.yml`: only
runtime observations establish an evidence class, and a model's declaration is
not proof) covers a relayed inventory exactly as it covers a relay reply. What
this ledger asserts about MASTER rests on static source reads, named per
section; no runtime evidence class is established.

## The honest headline

Nine of the twenty capabilities already exist in MASTER in Ruby-native form.
Three are partly present. Five name real gaps that collapse into four small
gated candidates. Two are deferred. One is rejected. Nothing is adopted
wholesale; no framework, runtime or memory store is imported. The inventory's
highest value is as a mirror: it confirms the harness architecture MASTER
already chose, and it isolates the few mechanisms worth building.

| # | capability (inventory) | disposition | where MASTER keeps it, or the candidate |
| --- | --- | --- | --- |
| 1 | persistent agency | present, bounded | `MASTER/lib/master/agent.rb`: the tool-call loop under step and failure budgets; always-on daemon rejected |
| 2 | standing intentions | candidate 1 | obligations now live as prose in TODO files and ledgers; a Ruby intent ledger with trigger, expiry, cooldown, state |
| 3 | background dreaming | candidate 2 | the ledger culture is the memory; a consolidation pass that emits operator-facing proposals |
| 4 | memory provenance | present | the evidence-class vocabulary plus relay admission rules; stricter than proposed |
| 5 | skill acquisition | candidate 3 | defect-shaped skills already compile into laws; procedure-shaped playbooks are the gap |
| 6 | skill retirement | candidate 3 | absorbed: every playbook carries its earning receipts and a retirement rule |
| 7 | cross-model skill transfer | partly present | text laws and detectors are model-neutral by construction; no further mechanism shown |
| 8 | skill compilation | partly present | `MASTER/lib/master/detectors.rb` compiles verified failures into principle-bound detectors |
| 9 | reflective evolution (GEPA) | deferred | offline reflection handing the operator persona proposals; nothing self-applied |
| 10 | Pareto candidate selection | present | the council's twelve proposals with reciprocal ballots; visual candidates compared against an unchanged control |
| 11 | reference trajectory learning | present | receipts and repair-journal preimages already are the reference trajectories |
| 12 | intelligence regression testing | candidate 4 | the baseline ratchet already forbids rising counts; the extension measures the `/fix` pipeline itself |
| 13 | minimal execution harness | present | MASTER is the custom minimal loop the inventory's harness paper says runtimes favour |
| 14 | repository mapping | partly present | law lookup and indexed prompts exist; discovery routing is the ergonomics ledger's item 5, not a new subject |
| 15 | sandboxed delegation | present | sandbox and process guard with read-only tool gates |
| 16 | event-sourced execution | present | receipts plus git history; the receipt schema is tested |
| 17 | browser-grounded perception | present | perception, browser engines, replay, probe, capture and the layout harness |
| 18 | prompt optimisation (DSPy) | deferred | with GEPA; the receipts are the training signal; nothing to build before a measured failure |
| 19 | evolutionary programming (OpenEvolve) | rejected | no demonstrated failure to close (YAGNI); council and visual candidates already search that space |
| 20 | durable checkpoints | present | the repair journal keeps interrupted preimages and receipts; git is the durable store |

## Agency, scheduling and dreaming

**Persistent agency (present, in bounded form).** `MASTER/lib/master/agent.rb`
opens with the whole design: ask the model, perform each proposed tool call,
record a receipt, repeat until the model answers without a call. The loop is
bounded by `DEFAULT_MAX_STEPS = 40`, `FIX_MAX_STEPS = 160` and
`REPEATED_FAILURE_LIMIT = 3`, and read-only sessions cannot turn the bound off.
That is the constitution's BOUNDED_OPERATIONS and FAIL_SAFE applied to agency
itself. An always-on daemon is therefore a regression, not an upgrade. Where
continuous operation is genuinely safe, MASTER already does it:
`MASTER/lib/master/release_schedule.rb` installs a LaunchAgent and refuses on a
production host, and the apps run `recurring.yml` jobs nightly.

**Standing intentions (candidate 1).** The inventory's observation is correct
about the gap: obligations with a trigger, expiry, cooldown and execution state
currently live as prose entries in TODO files and ledger text, which no job can
read. The shape is one Ruby-native intent ledger with exactly those four
fields, written by sessions and consumed by lanes that already run on a
schedule. Nothing new polls. Gate: it closes a named failure, an obligation
that expired silently, and it is one commit.

**Background dreaming (candidate 2).** Consolidation already happens socially:
INDEX rows, disposition ledgers, and the receipt that amended a landing after a
rebase. The gap is periodicity and authority. A consolidation pass over
accumulated ledgers, run after a threshold of landings rather than on a timer
nobody reads, would emit one advisory file for the operator, exactly like this
one. It never edits laws: the constitution outranks every actor in the system,
so consolidation outputs are proposals, and the operator decides.

## Learning from repairs

The inventory's Hermes section describes what MASTER already does for
defect-shaped knowledge. A verified failure becomes a detector:
`MASTER/lib/master/detectors.rb` defines `ruby_silent_rescue` under the
NO_SILENT_RESCUE principle with good and bad fixtures under
`MASTER/test/fixtures/laws/`. That is skill compilation with provenance: the
law names its principle, the fixtures name the failure, and the suite keeps
both honest.

The genuine gap is procedure-shaped knowledge: diagnostic playbooks naming the
symptom, the procedure, the repair, the regression test and the applicability
conditions. Candidate 3 is a playbooks directory where each entry must cite the
receipts that earned it, state its evidence class, and carry its own retirement
rule. No entry without an earning receipt; retirement when the receipts stop
matching the tree. The inventory's separate "skill retirement" capability
absorbs into this rule rather than becoming a mechanism of its own.

**Intelligence regression (candidate 4).** The inventory's warning that adding
capabilities can degrade previously successful behaviour (recorded as citation,
not verified) is already encoded here: `MASTER/lib/operator/baseline_ratchet.rb`
states the contract as a count that may fall and never rise. The unmeasured
surface is the `/fix` pipeline itself. Before any optimisation harness is
built, add the metric ratchet: gate pass rate, finding classes per pass and
receipt noise, tracked over time. If the metric is flat, no evolution machinery
gets built; YAGNI applies to the pipeline too.

## Memory and provenance

Memory provenance is present and stricter than proposed. Evidence classes bind
claims to runtime observations; relay replies are untrusted until admitted
through the gate; secrets never enter source, logs, prompts or commits; and
this session practised the same rule on the inventory itself, recording its
citations without believing them. No change.

Letta-style stateful memory is rejected. Git plus ledgers already give
provenance, diffs and review; a separate memory store would be a second copy of
knowledge with weaker binding, against DRY and against the tree's refusal of
second copies.

## Execution, perception, harness

Sandboxed delegation, event-sourced execution and durable checkpoints are all
present: sandbox and process guard with read-only tool gates, a receipt schema
with an enforcement test, the repair journal keeping interrupted preimages and
receipts, and git beneath everything. Browser-grounded perception is present in
depth: perception, browser engines, replay, probe, capture and the layout
harness. The minimal harness is the identity, not a gap: MASTER is already the
custom loop. Importing LangGraph, Letta or DSPy would add a second runtime
against RUBY_FIRST and PINNED_FETCH for mechanisms the loop already has.

## Evolution and optimisation

GEPA's reflective, multi-objective search is the inventory's most interesting
import and the most dangerous. Council personas are researched sources with
test-enforced charges: a registered seat needs its source and its voice, or the
council refuses to load. Evolving them automatically optimises the metric, not
the law, and drifts charges off their sources. The allowed shape is offline
reflection that hands the operator candidate personas as proposals; evolution
outputs never self-apply. DSPy and OpenEvolve defer for the same reason: there
is no measured failure to close, and the council's twelve-proposal ballot plus
the visual candidates' render-and-compare already give MASTER its own Pareto
surface. When the candidate 4 metric shows a flat or degrading pipeline,
revisit.

## What I would not absorb

1. No framework import, even as inspiration modules: RUBY_FIRST, and the
   supply-chain cost of a second runtime.
2. No always-on autonomy: bounded missions under operator authority stay
   constitutional; an unbounded agent is a FAIL_SAFE regression.
3. No vector or LLM memory store: DRY; provenance already lives in git and the
   ledgers.
4. No self-applied evolution: personas and the constitution change only through
   the operator; evolution outputs are proposals.
5. No lifting numbers from relayed inventories: a citation is not evidence
   until its source is opened.
6. No capability built before the failure it closes is named: YAGNI; each
   candidate below names one.

## If this gets landed

Four candidates, each one commit-shaped, no law moves:

1. Standing-intent ledger, fields trigger, expiry, cooldown, state, consumed by
   lanes that already run.
2. Ledger consolidation pass, emitting one advisory file for the operator.
3. Procedure playbooks with earning receipts, evidence classes and retirement.
4. The `/fix` pipeline metric ratchet, measured before any optimisation work.

Order: candidate 4 first, because it measures whether the others are needed at
all.

## Landing

This ledger is advisory only; no MASTER or RAILS source changes in this commit.
The claim `llm_technique_advisory_glm_20261219` clears per the index protocol.
Evidence established this session: static source reads of the MASTER and RAILS
paths named above; none for external citations, which remain unverified.
