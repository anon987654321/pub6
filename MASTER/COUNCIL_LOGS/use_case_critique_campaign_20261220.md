# Council critique campaign — semantic & perceptual use cases

2026-12-20. Response to the observation that recent work over-weighted mechanical
form and under-weighted semantic and perceptual critique. This campaign
rebalances the operating rhythm: mechanical detectors remain the floor;
semantic and perceptual judgment become the primary work.

The campaign does **not** claim live inference or rendered acceptance. It
defines the seats, the use cases, the questions, and the evidence class each
row requires. Live council ballots and visual-candidate runs remain the
acceptance path; this log makes the target set explicit so they stop being
optional afterthoughts.

## Operating rule for this campaign

1. Mechanical floor stays green (already true).
2. Every subsequent write pass or standing review must engage at least one
   row below through council or visual_candidates.
3. A row closes only with the evidence class named in its column — never by
   source inspection alone when the column says "rendered" or "journey".
4. Personas are drawn from the registered roster; no new personas invented.

## Core use-case set (product-intent aligned)

Drawn from `RAILS/apps.yml` product_intent, the open design-council residuals,
and high-value capability leads. Grouped so a single council session can
cover a coherent cluster.

### Cluster A — Discovery & first session (Brgen / Playlist / Maps)

| ID | Use case | Primary personas | Critique questions | Evidence class |
|----|----------|------------------|--------------------|----------------|
| A1 | Cold-start feed / first visit to a city | User Advocate, Product Strategist, Layperson, Skeptic | What does a new visitor see in the first 5 seconds? Is the local life promise visible without login? What confuses first? | Browser journey + semantic ballot |
| A2 | Front-page selection (design-council row 1) | Graphic Designer, Web Designer, Product Strategist, User Advocate | Where does the eye land? Does the selection serve "discover and participate in local life"? | **Rendered** blind candidates under AESTHETIC_CONVERGENCE |
| A3 | Compact Playlist player (row 10) | Web Designer, User Advocate, Electronic Music Producer, Film Editor | Does the compact player preserve listening continuity while staying secondary to the page? Does timing/feel survive the reduction? | **Rendered** + listening sample |
| A4 | Maps place understanding | User Advocate, Accessibility, Architect | Can a keyboard-only or screen-reader user understand and explore a place? Is the place substrate shared cleanly with other verticals? | Journey + a11y audit |

### Cluster B — Connection & communication (Dating / Messenger)

| ID | Use case | Primary personas | Critique questions | Evidence class |
|----|----------|------------------|--------------------|----------------|
| B1 | Dating personality-led prominence (row 13) | User Advocate, Ethics & Policy, Product Strategist, Skeptic | Does the surface lead with personhood rather than pure appearance? Consent and harm surfaces? | **Rendered** + policy review |
| B2 | Messenger reliability & presence | Reliability, User Advocate, Security, QA Engineer | What is the cascade when presence or delivery fails? Can the user tell the difference between "sent", "delivered", and "read" under failure? | Journey + failure injection |
| B3 | Consent and block/report paths | Ethics & Policy, Accessibility, User Advocate, Security | Can every party complete consent, block, and report flows with a screen reader or keyboard only? Is the evidence trail durable? | Journey + a11y + audit log |

### Cluster C — Transaction & decision (Marketplace / Takeaway / Amber)

| ID | Use case | Primary personas | Critique questions | Evidence class |
|----|----------|------------------|--------------------|----------------|
| C1 | Marketplace comparison (row 11) | Product Strategist, User Advocate, Pragmatist, Skeptic | Does comparison reduce or increase cognitive load? Is the cost of a decision clear? | **Rendered** candidates |
| C2 | Takeaway cost-first layout (row 12) | User Advocate, Product Strategist, Performance | Is "find suitable food quickly" served by cost-first, or does it bury suitability? | **Rendered** + timed journey |
| C3 | Amber reduced destinations + remembered start (rows 17–18) | User Advocate, Web Designer, Product Strategist, Graphic Designer | Do Today / Wardrobe / Discover cover the job "decide what to wear"? Does remembered start respect INTERACTION_CONTINUITY without trapping the user? | **Rendered** + session continuity |
| C4 | Optional mannequin interaction (row 19) | Graphic Designer, Photographer, User Advocate, Accessibility | Is the mannequin a better decision aid or a decorative distraction? Does it remain usable without pointer precision? | **Rendered** + a11y |

### Cluster D — Failure, tenancy, and system boundaries

| ID | Use case | Primary personas | Critique questions | Evidence class |
|----|----------|------------------|--------------------|----------------|
| D1 | Tenant isolation under concurrent use | Security, Data Steward, Reliability, Architect | Can data or presence leak across city/tenant boundaries under race or misconfiguration? | Isolation tests + adversarial review |
| D2 | Commerce ledger vs live payment path | Data Steward, Ethics & Policy, Reliability, Skeptic | Does the append-only ledger remain the source of truth when a payment provider fails or retries? | Ledger + failure injection |
| D3 | OpenBSD / deploy failure domains | Reliability, Security, Maintainer, Theo de Raadt seat | What is the cascade when relayd, NSD, or ACME fails? Is rollback exact-revision and serial? | Off-host failure rehearsal (still gated) |

### Cluster E — Perceptual & media integrity (STUDIO + face)

| ID | Use case | Primary personas | Critique questions | Evidence class |
|----|----------|------------------|--------------------|----------------|
| E1 | Particle face motion & latency | User Advocate, Film Editor, Accessibility, Performance | Does motion remain semantic under load? Microphone and animation latency on real devices? | Real-device capture + timing |
| E2 | Dilla / TRYM listening quality | J Dilla Theorist, Electronic Music Producer, Sound Engineer, Label Executive | Does the timing breathe? Does the mix survive small speakers? Is it a single or just a loop? | **Listening** evidence |
| E3 | Selfie / LoRA consent & likeness | Ethics & Policy, Photographer, User Advocate, Security | Is consent action-specific and durable? Can likeness be reviewed before publication? | Consent ledger + human review |

## Immediate next actions (ordered)

1. **Pick one cluster** (recommend starting with A or C because several rows already sit in the design-council residual list).
2. Seat the named personas against the cluster’s use cases in a live or scripted council run; publish the full chat log (model, system prompt, user prompt with the use-case description, raw reply) exactly as the existing council plumbing requires.
3. For every row whose evidence class is **Rendered**, open a visual_candidates run under AESTHETIC_CONVERGENCE; do not accept on wireframe or source.
4. For listening rows, require actual audio evidence; do not accept on code inspection of sequencers or envelopes.
5. Record every ballot and every gap in a dated council log; feed rejections into the next `/fix` pass as `@council_feedback`.
6. Promote any durable semantic finding into a standing intent or a precise RAILS/MASTER backlog entry with its evidence class attached.

## What this campaign deliberately does *not* do

- It does not invent expanded checklist text for the nineteen collapsed groups.
- It does not claim pixel or listening proof that has not been produced.
- It does not replace mechanical detectors; it stops treating them as the main activity once the floor is green.
- It does not expand the persona roster; it uses the registered seats.

## Status

Campaign defined and receipted. No use-case row is closed. The operating
rhythm is now explicit: semantic and perceptual critique against this set is
the primary work; mechanical form is background maintenance only.
