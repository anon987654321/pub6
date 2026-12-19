# Three relayed mandates reconciled and landed against MASTER

Written 2026-12-19, the session that landed reasoning strategies, the design
methodology and the reconciliation ledger, on MASTER after `73bb495a`. The
operator relayed three external logs in one session: a 336-item consolidated
implementation checklist over the whole repository, an adversarial design
council over Brgen, its verticals and Amber, and a proposed permanent
architecture for internalising design methodology. This receipt dispositions
all three. Per the standing evidence discipline, the relayed logs are
external references, not authority; the constitution outranks every actor;
and nothing was adopted wholesale.

## Scope honesty about the checklist

The checklist arrived with its accordion collapsed: item-level text exists in
this session only for the cognitive-architecture group (16 named items). The
other nineteen groups were reconciled at group level against named carriers;
their per-item reconciliation needs the expanded checklist text and remains
open. The checklist's own status line agrees: all items start unchecked
because the repository had not been reconciled against them, and existing
implementations are to be verified and retained rather than rewritten.

## Cognitive architecture: 16 items, all resolved

Ten strategies were genuinely absent as named techniques and are now native
in `MASTER/lib/master/reasoning.rb` with contract tests in
`MASTER/test/test_reasoning.rb`: best-of-N with an independent judge, tree of
thoughts with prune-by-score, graph of thoughts with merge rounds,
self-consistency with majority vote and agreement, mixture of agents with an
aggregator, reflexion with a file-backed failure memory, iterative
self-refine with an ACCEPT exit, independent chain of verification with
cross-checked revision, step-back prompting, analogical reasoning with
deterministic Ruby-side retrieval, counterfactual assumption flips, process
supervision with first-defect reporting, adaptive test-time compute with an
escalation ladder, and evidence-based routing that fails loudly without
measured scores. Two items are carriers, recorded in the registry rather than
duplicated: ReAct is `Agent` (tool calls with receipts under step budgets) and
deterministic reasoning is the law and checks suite (verified execution). The
registry refuses to execute a carried strategy natively and every run is
bounded by an explicit call budget with per-step receipts.

The advisory ledger `llm_technique_advisory_glm_20261219.md` had already
dispositioned the twenty capabilities behind the OpenClaw, Hermes,
evolutionary-intelligence and context-engineering groups: nine present, three
partly present, four gated candidates — all four now landed
(`standing_intents.rb`, ledger consolidation, the playbook lane, the /fix
metric ratchet), two deferred, one rejected on YAGNI. That disposition
carries over unchanged; unattended execution, adversarial council, /fix
verification, the RAILS shared layers, Brgen and its verticals and Amber
reconcile to the carriers named in apps.yml and the RAILS contract suite,
which `run_apps.rb` and the push gates already exercise.

## Design methodology: internalised through the existing constitution

The third mandate asked for constitutional principles, executable
verification and accumulated experience — explicitly not another sprawling
collection of Markdown. Reconciliation showed v1.6.13 already carried most of
the methodology: SUBTRACTION_FIRST, SUBTRACTION_CHALLENGE, AESTHETIC_CONVERGENCE,
MINIMUM_EXPRESSION, STRUCTURAL_ELEGANCE, RAMS, NIELSEN, INTERACTION_MODEL,
WAYFINDING, PROGRESSIVE_DISCLOSURE, COMMERCE, TRUTHFUL_INTERFACE, REACH
through AUTH, MOTION, PRODUCTIVE_DISSENT, and craft_sources spanning Rams,
Bringhurst, Strunk and White, Vignelli, Hara, Okakura, Tufte, Norman, Krug,
Alexander, Nielsen and WCAG 2.2. The gaps were narrow and are now filled in
v1.6.14: COGNITIVE_ECONOMY (minimise total human effort, not visible
elements), CONTEXTUAL_DENSITY, CALM_TECHNOLOGY, INTERACTION_CONTINUITY and
PRODUCT_CHARACTER as design laws; AESTHETIC_CONVERGENCE extended with
refinement and reinvention so the candidate ladder is baseline, refinement,
subtraction, recomposition and reinvention under identical conditions; and
the new laws bound into existing craft_sources entries plus one new lineage
(Weiser and Brown, Calm Technology). `data/law_evidence.yml` carries the
evidence class and criterion for every new law, so the laws stay auditable.

Executable verification: three deterministic detectors landed in
`lib/master/detectors.rb` with good and bad fixtures — html_redundant_heading
(DOCUMENT_ESSENTIALISM), html_excessive_nesting (MARKUP) and
css_decorative_motion (MOTION). The subjective rows of the defect table
(poor alignment, weak typography, cognitive overload, generic identity) stay
where the constitution puts them: council critique with rendered evidence,
never a detector alone.

Product intent (#5) lives in `RAILS/apps.yml product_intent` — ten products,
one sentence each — satisfying the requirement to store product-specific
intent in existing product contracts while universal laws stay in the
constitution. Cumulative design intelligence (#6) needs no new store: the
repair journal keeps preimages and receipts, ledgers keep rejected
alternatives, and the ledger consolidation pass consolidates experience; the
mandate's example cases (carousel gesture skill, BIZ typography transfer)
are the playbook lane's exact shape and are recorded as playbook candidates,
not built without an earning receipt. Design acceptance gates (#7) map onto
the fix loop's existing gates and AESTHETIC_CONVERGENCE; recursive
self-application (#9) is the fix loop applied to MASTER itself, already the
bare `/fix` default.

The design council's render-dependent rows (compact Playlist player,
Amber's three destinations and preferred starting view, front-page selection)
remain INCONCLUSIVE by constitutional rule: source never proves pixels, and
the blind candidate comparison machinery in `visual_candidates.rb` is the
prescribed path when those land.

## Status

PASS for what this session claims: the reasoning strategies, the
constitutional amendments, the detectors, the evidence guide, the agent
contract regeneration and product intent are landed, tested and receipted
below. INCONCLUSIVE for every item whose acceptance requires rendered or
measured evidence. The expanded per-item reconciliation of the nineteen
collapsed checklist groups remains open until the expanded text arrives.
