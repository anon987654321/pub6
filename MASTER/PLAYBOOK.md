# MASTER playbook

Optional working guidance derived from pub5. The [constitution](constitution.yml)
governs it. Load only the relevant sections; no runtime or special tool is required.
Instructions describe a method, not proof that the method ran.

## /fix

The purpose of /fix is better artifacts, not merely cleaner diagnostics.
For every requested domain, begin with its intended behavior and the actual
experience or outcome it should deliver. Look for consequential semantic
defects and perceptual defects wherever the artifact has a perceivable form.
Mechanical checks protect the work; they are not a substitute for judgment.

Prioritize findings by user impact and risk rather than ease of measurement.
Do not exhaust the repair budget on formatting or checker maintenance while
important semantic or perceptual findings remain unexplored. If a requested
review lacks execution, rendering, playback or independent reviewers, record
that limitation and perform the useful review and repair that remain possible.
Never infer an overall plateau from a clean mechanical pass alone.

1. Establish the requested outcome, scope, invariants and actual capabilities.
   Inspect current source and existing tests. Record comparable baseline evidence
   where needed; do not require every unrelated audit before useful work.
2. Separate mechanical findings (syntax, linters, deterministic transforms),
   semantic findings (intent, contracts, architecture, security) and perceptual
   findings (rendered interfaces, sound, motion). A green linter is not semantic
   or visual approval. A warning count is not a measure of understanding.
3. Find the owner of each defect. Prefer deletion, reuse, consolidation and the
   smallest reversible repair. Preserve successful qualities; do not rewrite a
   working system solely to satisfy a shape metric.
4. For substantial design or architecture work, use the exploration and critique
   method below. A deterministic repair needs no invented alternatives.
5. Apply the selected change within scope. Run the affected tests first, then
   expand according to actual dependency and risk. Compare before and after.
   Keep independent verified improvements when another objective is blocked.
6. Publish only authorized changes, with evidence tied to the exact revision.
   Report test, delivery and live-use claims separately. Record remaining
   defects without calling the entire task complete.

Continue while evidence supports useful improvements. Stop on a genuine plateau,
unresolved safety conflict, missing capability or exhausted authorized resources.
Do not repeat a failed experiment on unchanged inputs. Resume from the last
verified change, not from a narrated or simulated checkpoint.

## Critique and alternatives

For substantial exploration, generate 10–50 materially different directions
while retaining the underlying architecture, identity and essential behavior.
Vary structure, reading order, hierarchy, grouping, density, interaction,
disclosure, responsive flow and subtraction; color changes alone are not distinct.

Select specialists by the artifact: architecture, software engineering, security,
accessibility, typography, graphic and interaction design, acoustics or music
production as applicable. Give each the same evidence and relevant principles,
not an indiscriminate catalogue. Each contribution identifies the affected
location, observed problem, rationale, proposed repair and a falsifiable test.

Let specialists challenge one another's findings and alternatives in at least
two reciprocal rounds for substantial work. Revise proposals and retain objections.
The strongest available adjudicator chooses the best supported ideas, compares
them against the existing artifact, and explains tradeoffs and rejections.
No candidate with an unresolved critical objection is eligible. A real safety
or accessibility failure cannot be waived by aesthetic preference or a score.

Use actual independent reviewers or models when available and authorized.
For independent deliberation, collect initial reviews separately before sharing
objections; retain reviewer identity or model/run provenance and the actual
responses in the host's existing evidence. Do not call repeated invocations of
one model a diverse model council. Use local reviewers or explicitly authorized
providers; absence of permission never justifies source disclosure. A single
model may use specialist lenses, but must call them lenses, not independent
reviewers. If independence is unavailable, label that part INCONCLUSIVE and
continue useful work without it. Report requested, generated, distinct and tested counts
separately. Partial exploration is not completed exploration. Keep the original
when no candidate demonstrates improvement.

## Craft

- Strunk & White: omit needless words; prefer concrete verbs, parallel structure
  and short, accurate explanations. Comments explain non-obvious reasons.
- DRY, KISS, SOLID and POLA: one owner, clear responsibilities, small interfaces,
  predictable behavior. Delete redundant abstractions before adding new ones.
- Bringhurst and Swiss typography: readable measure, consistent rhythm, aligned
  baselines, legible type hierarchy, restrained families and left-aligned prose.
- Dieter Rams: useful, understandable, honest, unobtrusive and as little design
  as possible. Japanese aesthetics and Tadao Ando: meaningful negative space,
  proportion, rhythm, material honesty and quiet contrast; not ornamental mimicry.
- Nielsen Norman Group and Baymard: visible task state, familiar affordances,
  error prevention and recovery, accessible navigation, progressive disclosure.
  Prefer native controls; preserve the primary action on narrow screens.

Judge the rendered product in order: purpose, structure, composition, detail,
behavior. Locate the winning computed style and source owner before changing CSS.
Use shared layout primitives instead of stacking overrides. Compare actual
screens at relevant viewports; exercise keyboard, touch, focus, contrast,
reflow, errors and recovery. Retain a product's own identity; borrow useful
mechanics, not competitors' visual skins.

Product-specific decisions remain with product contracts. For example, Brgen
and Amber's Swiss sans stack and terminal monospace exception belong to their
existing typography policy, not every interface. Sound and motion are product
behavior: compare timing, hierarchy, accessibility, mix and graceful failure
using real playback and measurements. Artistic approval is not a test result.

## Verification without bureaucracy

Distinguish invariants from advisory budgets and diagnostic heuristics. Preserve
safety, privacy, data and behavior. File counts, size ceilings, stylistic scores
and similar proxies are advisory unless explicitly made requirements; improve
them by changing the underlying problem, not by raising a ceiling to hide it.

Compare stable failure identities, direction, recorded limits and exact deviation.
An unchanged or improving pre-existing failure is not a new regression. It is
still a failure. Missing, stale, malformed or unmeasured evidence is never a
standing failure that excuses new defects. Do not infer a clean result from
missing output or an incomplete report; check exit status and actual coverage.

Reuse proof only when its relevant source, configuration, tools, policy and
environment match. Include cross-tree dependencies and any live state that matters.
Check inputs before and after long measurements. Stale results are diagnostic.
Do not launch expensive cold audits just to populate a preflight cache; obtain
required closing proof before claiming acceptance. Share existing measurements
only where coverage and failure semantics match.

Use existing host tools, Ruby and platform-native facilities where appropriate.
Prefer bounded, local, read-only inspection before mutation; preserve source
privacy and explicit spending or disclosure boundaries. Do not run heavy repair
or verification on production systems. A host without execution or browser
capability can propose and reason but cannot claim verified execution or rendering.

## Learning

Retain the problem, tested alternatives, evidence, chosen repair, tradeoffs and
remaining uncertainty when useful for future work. Distinguish confirmed outcomes
from promising ideas. Reuse a lesson only when its context applies. Update the
canonical owner rather than accumulating a second catalogue or telemetry system.

Measure time to first verified improvement, repeated work, operator intervention
and correctness. Every mechanism must earn its existence through demonstrated
correctness, safety, quality or productivity. Avoid machinery that merely
administers other machinery.

## Applying /fix to multiple domains

A request such as `/fix MASTER OPENBSD STUDIO BIZ` selects four domains in
the host agent's actual target checkout(s), not four executable subcommands.
`/fix RAILS` selects only Rails. Resolve each domain to its current source
owner and revision before editing; all five domains are sibling root trees in pub6.
A historical reference door is not a writable target. Never silently switch
repositories, expand scope, or create missing product trees.

Work in dependency order where necessary; otherwise start with the smallest
independent defect that can be verified. Record baseline evidence only for
the affected behavior. If a domain is missing, blocked or lacks a required
capability, record its status and continue independent authorized work.
A shared dependency change requires evidence for affected consumers; do not
edit an unselected domain without authority. Recheck dependent evidence when
its inputs change.

Report each domain's target revision, changes, mechanical, semantic and
perceptual evidence (where relevant), remaining gaps and publication receipt.
Use the constitution's four verdicts per claim. A combined acceptance claim
is PASS only if every requested domain has sufficient current evidence for
its requested outcomes. A contradicted claim is FAIL; missing coverage is
INCONCLUSIVE. A refused action is REFUSED, not a reason to abandon unrelated
safe work. A single successful change never establishes whole-tree acceptance.

## Applying /fix to MASTER

Inspect the constitution, operator card, playbook, optional checker and
their existing tests. In a legacy checkout, inspect the actual runtime and
its entrypoints instead. Preserve the constitution as the single normative
owner; remove duplicate policy and unnecessary machinery before adding code.

Review command intent, source ownership, startup cost, failure handling,
scope isolation, privacy boundaries and evidence integrity. Exercise actual
entrypoints when present, including success, invalid input, missing capability,
partial evidence and failed commands. Verify that a failed test cannot become
a successful completion claim. For a runtime or UI change, measure cold and
warm startup and render or exercise the actual affected surface. For a
prompt-only change, evaluate representative tasks with a capable agent; do
not claim execution, independent deliberation or performance from prose alone.

## Applying /fix to OPENBSD

Load the current host and release contracts. Inspect configuration ownership,
service dependencies, shell portability, permissions, privilege boundaries,
network exposure, backup and rollback. Prefer native OpenBSD validation
tools on a matching disposable host. Check PF rules, DNS and DNSSEC, HTTP
and certificate handling, relayd and application service startup where
affected. Preserve SSH access, existing data and live credentials.

Use read-only source inspection or syntax checks on other hosts where useful,
but label platform-specific behavior INCONCLUSIVE until verified on OpenBSD.
Do not perform heavy repair, builds or broad audits on production (including
vm23). Never reload firewall rules, rotate credentials, change live DNS or
deploy merely because a repair was requested. Test installation and recovery
in an isolated matching environment; production deployment is a separate
authorized action with separate evidence.

## Applying /fix to STUDIO

Locate the editable source, generators, reference material, rights and
provenance. Separate deterministic defects from aesthetic and creative
judgments. Preserve originals, reproducible inputs and the intended artistic
identity. Review the actual output, not just parameter lists.

For music, render representative passages and compare groove, voicing,
dynamics, timing, mix, transitions and playback reliability. For photography
and video, inspect full-size frames, composition, geometry, light, continuity
and identity fidelity under comparable inputs. Apply the specialist critique
and alternative selection method to substantial changes; retain failed or
unheard candidates as unverified, not winners. Use authorized local tools
or explicitly approved services. Do not disclose private source or imagery
to external models without permission. Report measurable checks separately
from aesthetic judgment and human approval.

## Applying /fix to BIZ

Inspect the current editable documents, calculations, assumptions, evidence
and intended audience. Separate spelling, layout and arithmetic checks from
strategic critique. Trace claims to dated sources, identify unsupported
assumptions, and compare feasible alternatives against costs, benefits,
risks, constraints and explicit success criteria. Check sensitivity to
material assumptions and distinguish a forecast from an observed result.

For substantial proposals use appropriate specialist lenses (commercial,
financial, operational, legal and design as relevant) and reciprocal critique.
Recalculate changed models and inspect rendered documents for hierarchy,
legibility, completeness and consistency. Preserve source records, private
data and originals. Do not equate a polished proposal with validated demand,
legal compliance, financing or stakeholder approval. External submissions
and commitments require separate authorization and evidence.

## Applying /fix to RAILS

In a coding agent with the Rails repository available, `/fix RAILS` means
a scoped repair request; the runtime entry point is `MASTER/bin/master fix RAILS`. Load the
constitution, this playbook and relevant reference entries; inspect the
current target's local contracts. Use existing host tools, not a new runtime.

Start with one representative surface, such as Brgen's messenger, post
layout or marketplace. Inventory its actual views, controllers, styles,
shared components and routes. Capture the original rendered layout at
desktop and mobile widths, including empty, populated and error states.
Check what users can actually do, not merely whether the markup parses.

Separate mechanical repairs from semantic and visual work. Review meaning,
ownership, data flow, permissions, navigation, hierarchy, typography,
spacing, density and affordances. For substantial redesigns, explore 10–50
distinct alternatives, conduct the reciprocal critique above and select by
observed usability, fidelity, accessibility and preserved behavior. Do not
mistake unrendered mockups or one model's role-playing for independent proof.

Implement the selected changes in the actual source owner. Exercise the
same tasks and states again in a real browser: keyboard and touch, focus,
reflow, navigation, forms and failure recovery. Compare before/after
screenshots and affected functional tests. Preserve product-specific
contracts. Publish an exact verified revision only with authority.
If a browser, application, model or credential is unavailable, report the
affected capability as INCONCLUSIVE and finish independent work. Do not
mark the entire Rails tree PASS based on one successful surface.

Pub6 supplies this method, not the application, independent reviewers,
browser or deployment machinery. The semantic and visual workflow has
not yet been demonstrated end to end under pub6.

## Domain reference doors

Read the relevant original contract before working in a recovered domain:

- [Rails](https://github.com/anon987654321/pub5/blob/e287745b75da24922963820cc274b4edb751414d/RAILS/README.md): shared engine impact, canonical app
  inventory, visual identity, source ownership, security and outbound
  network boundaries. Keep Brgen's multi-city identity and tenant behavior.
- [OpenBSD](https://github.com/anon987654321/pub5/blob/e287745b75da24922963820cc274b4edb751414d/OPENBSD/README.md): mirrored configuration, guarded
  validation, backup and install, pinned releases. Heavy work belongs off
  production; a successful source check is not a successful live release.
- [STUDIO](https://github.com/anon987654321/pub5/blob/e287745b75da24922963820cc274b4edb751414d/STUDIO/README.md): keep creative source, provenance,
  rights, consent, private originals and delivery evidence separate.
- [Photography](https://github.com/anon987654321/pub5/blob/e287745b75da24922963820cc274b4edb751414d/STUDIO/lora/README.md): geometry, light, expression
  and optical signature fail independently. Correct capture defects at
  capture; use post-processing for optical character. Inspect finalists at
  full size, compare under controlled inputs, and require independent
  authorized likeness evidence and a human verdict. Do not hide a failed
  identity match behind aesthetic scores.
- [Music and RG-69](https://github.com/anon987654321/pub5/blob/e287745b75da24922963820cc274b4edb751414d/STUDIO/dilla/README.md) and
  [harmonic vocabulary](https://github.com/anon987654321/pub5/blob/e287745b75da24922963820cc274b4edb751414d/MASTER/data/music_theory_chords.yml):
  preserve voice-leading, measured timing, groove, dynamics and mix.
  Distinguish measured source fragments from completed transcriptions and
  engine assumptions. Compare audible renders, not parameter lists alone.
- [BIZ](https://github.com/anon987654321/pub5/blob/e287745b75da24922963820cc274b4edb751414d/BIZ/README.md): separate editable drafts from published
  documents. Trace claims, assumptions and arithmetic; inspect rendered
  pages and never claim funding, approval or legal effect without evidence.

These links are pinned historical reference doors, not proof of present
application state. The current target's contract must be checked afresh.

## Recovery sources

[REFERENCE.yml](REFERENCE.yml) preserves all 377 statement rows and the 291
principle entries from the pinned pub5 Law document, including historical
coverage gaps. Load relevant entries on demand. Its original detector fields,
severity and ceilings are historical metadata, not active pub6 policy.

This remains a selective recovery, not a migration of the full executable
catalogue, runtime, application contracts, creative corpora or automation.
Preserve the original repository as the detailed reference. The pinned pub5
revision is [e287745](https://github.com/anon987654321/pub5/tree/e287745b75da24922963820cc274b4edb751414d).

- [Repair and measurement history](https://github.com/anon987654321/pub5/blob/e287745b75da24922963820cc274b4edb751414d/TODO.md)
- [Review brief and craft principles](https://github.com/anon987654321/pub5/blob/e287745b75da24922963820cc274b4edb751414d/MASTER/lib/review/council/critique/context.rb)
- [Reciprocal review](https://github.com/anon987654321/pub5/blob/e287745b75da24922963820cc274b4edb751414d/MASTER/lib/review/council/tribunal.rb)
- [Candidate selection](https://github.com/anon987654321/pub5/blob/e287745b75da24922963820cc274b4edb751414d/MASTER/lib/fix/best_of_n.rb)
- [Regression comparison](https://github.com/anon987654321/pub5/blob/e287745b75da24922963820cc274b4edb751414d/MASTER/lib/operator/check_regression.rb)
- [Exact evidence reuse](https://github.com/anon987654321/pub5/blob/e287745b75da24922963820cc274b4edb751414d/MASTER/lib/operator/ratchet_cache.rb)
- [Product typography policy](https://github.com/anon987654321/pub5/blob/e287745b75da24922963820cc274b4edb751414d/MASTER/lib/design/typeface.rb)

The original research and product-specific material remain there. Recover further
material by relevance, with provenance and actual validation; do not assume
everything has already been transferred.
