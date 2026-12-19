# The design council's ultra-minimalist redesign, dispositioned against pub6

Written 2026-12-19, landing session over RAILS at `9bf381d7`..`73bb495a`. The
frame appears once, per the single-model convention: the operator relayed an
adversarial design council over a proposed minimalist redesign of Brgen, its
seven verticals and Amber. Ten disciplinary perspectives, a cross-examination
table, four front-page alternatives with simulated approval scores, a
vertical-by-vertical subtractive critique, a revised Amber concept, a calm
technology table, a proposed visual constitution and a 30-item revised
implementation checklist.

Evidence discipline first: the perspectives are simulated, not statements by
the named individuals, and the log itself closes with the honest status —
INCONCLUSIVE, proposals not implemented, not rendered against current pub6
source, not tested with real users. The relayed image links are recorded as
unverified citations; no image was opened. What this ledger asserts about
pub6 rests on static source reads, named per row. Per the constitution, the
checks that render pixels (AESTHETIC_CONVERGENCE, OPERATOR_RENDERED) keep
their authority: source-level evidence below is a lead, never render proof.

## Reconciliation of the 30-item revised checklist

| # | checklist item | disposition | carrier or evidence |
| --- | --- | --- | --- |
| 1 | activity-centric discovery | INCONCLUSIVE | requires rendered comparison under AESTHETIC_CONVERGENCE; intent recorded in apps.yml product_intent |
| 2 | retain visible essential navigation | present as law | NIELSEN + INTERACTION_MODEL + WAYFINDING; REACH forbids gesture-only paths |
| 3 | context-aware universal search | partly present | brgen has full-text FTS5 search, palette and recent searches (apps.yml features); scoped-surface refinement is unverified |
| 4 | preserve anonymous browsing | present | visitor photo/multimodal upload noted open in apps.yml; auth-optional surfaces remain per apps.yml features |
| 5 | shared interaction grammar | present as law | PATTERNS_IN_CONTEXT + PRODUCT_CHARACTER + __shared gem as the shared owner |
| 6 | unify typography and spacing | present | TOKENS + BRINGHURST + SPATIAL_DISCIPLINE + PROPORTION (8 px rhythm, declared scales) |
| 7 | remove redundant headings and explanatory copy | now mechanical | html_redundant_heading detector (DOCUMENT_ESSENTIALISM) landed in MASTER/lib/master/detectors.rb |
| 8 | eliminate unnecessary cards and containers | now mechanical | html_excessive_nesting detector (MARKUP) landed |
| 9 | task-appropriate information density | present as law | CONTEXTUAL_DENSITY (new, v1.6.14); Tufte lineage extended in craft_sources quantitative_information |
| 10 | persistent compact Playlist player | INCONCLUSIVE | requires render; AESTHETIC_CONVERGENCE governs the comparison when run |
| 11 | compact Marketplace comparison view | INCONCLUSIVE | requires render; CONTEXTUAL_DENSITY sets the law |
| 12 | Takeaway price and delivery priority | partly present | COMMERCE shows full cost before commitment; layout priority is a render question |
| 13 | Dating personality-led | INCONCLUSIVE | consent and safety controls are law (REACH, TOUCH); prominence balance needs rendered evidence |
| 14 | separate TV discovery from playback | INCONCLUSIVE | requires render |
| 15 | functional rather than decorative cartography | present as law | COLOR_RELATIONSHIPS (colour by role, not swatch) + DATA_INK; map tiles themselves unverified |
| 16 | preserve Messenger delivery feedback | present as law | TRUTHFUL_INTERFACE forbids unmeasured success; actual wiring unverified |
| 17 | Amber reduced to Today, Wardrobe and Discover | INCONCLUSIVE | requires render; amber_wardrobe contract tests exist in RAILS/test |
| 18 | remember preferred Amber starting view | INCONCLUSIVE | INTERACTION_CONTINUITY (new, v1.6.14) is the law; implementation unverified |
| 19 | mannequin interaction optional | partly present | PARTICLE_IDENTITY requires rendered evidence and forbids obstruction; MOTION respects reduced motion |
| 20 | equivalent touch, text and voice controls | present as law | REACH + TOUCH (44 px targets, single-tap equivalents); multimodal equality needs no new law |
| 21 | implement calm technology principles | present as law | CALM_TECHNOLOGY (new, v1.6.14); MOTION + REINISCH carry the mechanical floor; css_decorative_motion detector landed |
| 22 | preserve interaction state across navigation | present as law | INTERACTION_CONTINUITY (new, v1.6.14); mechanical verification remains open |
| 23 | benchmark animation battery and performance costs | partly present | MOTION bounds duration and flashes; BOUNDED_OPERATIONS governs cost; no battery benchmark exists — evidence gap recorded, not built blind |
| 24 | subtraction testing in /fix | present | fix loop step 5 (deletion, direct correction, reuse) + SUBTRACTION_CHALLENGE + AESTHETIC_CONVERGENCE extended with refinement and reinvention candidates; detectors make three subtraction failures mechanical |
| 25 | generate and render competing candidates | present | MASTER/lib/master/visual_candidates.rb: control plus 3–50 complete source alternatives, re-rendered both sides |
| 26 | blind council comparisons | present | visual_candidates candidate_ballots: independent judgments before discussion, authorship and order concealed |
| 27 | verify actual user journeys | present | MASTER/lib/master/verification.rb runs the product-owned suites as fixed commands |
| 28 | reject visual improvements that degrade usability | present as law | AESTHETIC_CONVERGENCE: stop when further edits harm; MINIMUM_EXPRESSION weighs tradeoffs, not taste scores |
| 29 | regression-test accessibility and performance | present as law | accessibility group (REACH, CONTRAST, STRUCTURE, FOCUS, TOUCH, MOTION, AUTH); RAILS contract suite runs per landing |
| 30 | iterate until evidence-based convergence | present as law | AESTHETIC_CONVERGENCE stopping rule + fix plateau: unchanged verified cosmetic finish before PASS |

The four front-page alternatives (editorial, geographic, intent-driven,
search-first) and the simulated approval scores are recorded as one model's
proposals. Per the constitution, adopting any front page requires the blind
candidate comparison the council itself describes; a simulated vote cannot
select a shipped interface.

## What this session landed

RAILS/apps.yml gains `product_intent`, the governing intent for each of the
ten products (Brgen, Playlist, Marketplace, Takeaway, Dating, TV, Maps,
Messenger, Amber, MASTER), so every interface decision has a named target.
Constitution v1.6.14 adds COGNITIVE_ECONOMY, CONTEXTUAL_DENSITY,
CALM_TECHNOLOGY, INTERACTION_CONTINUITY and PRODUCT_CHARACTER, extends
AESTHETIC_CONVERGENCE with refinement and reinvention candidates, and binds
the new laws into craft_sources (Alexander extended to PRODUCT_CHARACTER,
Tufte to CONTEXTUAL_DENSITY, Norman and Krug to COGNITIVE_ECONOMY, Weiser and
Brown as the new calm_technology lineage). Three detectors make the council's
deterministic design defects refuse-able at scan time. The proposed visual
constitution palette (#171717…#ffffff) and spacing rhythm (4–48) are recorded
here as council proposals; TOKENS already routes colour, type and space
through one token source, and any palette change must go through
design_tokens.yml with rendered contrast evidence, not through a relayed log.

Every render-dependent row stays INCONCLUSIVE by design: the constitution
forbids declaring perceptual acceptance from source alone.
