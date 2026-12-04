# MASTER playbook

Optional working guidance derived from pub5. The [constitution](constitution.yml)
governs it. Load only the relevant sections; no runtime or special tool is required.
Instructions describe a method, not proof that the method ran.

## /fix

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
A single model may use specialist lenses, but must call them lenses, not
independent reviewers. Report requested, generated, distinct and tested counts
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

## Recovery sources

This is a selective distillation, not a migration of the full Law catalogue,
runtime, application contracts, creative corpora or operational automation.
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
