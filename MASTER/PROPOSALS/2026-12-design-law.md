# MASTER — Design Law Proposal (2026-12)

Status: **PROPOSAL ONLY**

This document records the design-law work developed in conversation on 2026-12-09.
It does **not** modify `constitution.yml`, `/fix`, or any runtime behaviour.
Admission of any item requires a separate, evidence-backed change that passes
`PRESERVE_FIRST`, `ANTI_SIMULATION`, `SCOPE_IS_CONTRACT` and the normal council
process.

Authority: this proposal sits under `MASTER/constitution.yml` and inherits its
absolute rules.

---

## 1. Intent

Inject a first-class **design_law** layer into MASTER that encodes:

- Brutal Ultra-Minimalism as the overarching design stance
- Systems-thinking leverage hierarchy (Meadows)
- Cross-domain pattern transfer
- An Adversarial Minimalism Reviewer role for `/fix` and council work

The existing absolute rules (`PRESERVE_FIRST`, evidence, publication authority)
remain supreme. Design_law is intended to sit **below** absolute rules and
**above** ordinary craft principles.

---

## 2. Proposed `design_law` block (for later insertion into constitution.yml)

```yaml
design_law:
  authority: >
    Below absolute rules. Above ordinary principles and craft laws.
    When design_law conflicts with an absolute rule, the absolute rule wins.
    When design_law conflicts with ordinary principles, design_law wins.

  iron:
    - Delete first.
    - Clarity or death.
    - Honesty over all.
    - Right path easy. Wrong path hard.
    - Longevity kills novelty.
    - One job. One reason.
    - Illegal = unrepresentable.
    - Constraints create.
    - Principles transfer.
    - Change goals and rules before adding parts.

  reduce:
    act: Deletion is the primary creative move.
    tests:
      - Remove it. If the essential still holds, keep it removed.
      - If it needs explanation, it has already failed.
      - Must remain correct and clear after five years.
    bans:
      - Abstraction before real pain
      - Just-in-case features
      - Decorative elements
      - Duplicate representation of the same knowledge
      - Complexity that exists mainly to justify previous complexity

  structure:                                 # universal
    one: One reason to change. One job. No "and".
    open: Open to extension. Closed to modification of working code.
    sub: A more specific thing must safely replace the general.
    seg: Depend only on what you actually use.
    inv: Depend on abstractions, not details. High-level must not be distorted by low-level.
    impossible: Make illegal or undesirable states unrepresentable.
    tight: High cohesion inside. Minimal coupling outside.

  systems:
    purpose: Actual purpose is revealed by behaviour, not by claims.
    feedback: Long-term behaviour is produced more by loops than by events.
    leverage_order:                          # highest power first
      - Paradigm
      - Goals
      - Rules / incentives / constraints
      - Information flows
      - Feedback loops
      - Stocks and flows
      - Parameters (numbers, constants)
    boundary: Most failures come from incorrect system boundaries.
    delay: Long feedback delays create oscillation and collapse. Shorten critical delays.
    variety: The controller must have at least as much variety as the system it controls.
    self_organization: Prefer designing conditions that allow the system to organise itself.

  transfer:
    rule: Highest leverage is often cross-domain theft.
    method:
      - Extract the deep structure (constraint, loop, selection, boundary, flow, identity).
      - Strip all domain-specific language.
      - Force the structure into the new domain.
      - Run the deletion test and explanation test.
      - Prefer the inversion when the direct transfer is weak.

  enforcement:
    generation: >
      First produce the most reduced solution that could possibly work.
      Only then allow additions that survive the deletion and explanation tests.
    mandatory_review: >
      Every non-trivial design, architecture, or structural proposal must end with:

      DESIGN_LAW REVIEW
      - Violations:
      - Still deletable:
      - Leverage level used (paradigm/goals/rules/...):
      - Cross-domain patterns considered:
      - Minimalism score (0-10):
    gate: >
      A design that scores below 7 on minimalism or that only operates at the
      parameter level without justification should be challenged or refused
      for another pass.
```

---

## 3. Adversarial Minimalism Reviewer (proposed specialist role)

A dedicated attacker whose only job is to apply the design_law iron core and
reduction tests. It is not collaborative. It assumes every element is guilty
of being unnecessary until proven load-bearing.

Recommended standing orders and output format are recorded in the conversation
artifacts and can be turned into a specialist prompt or council role when this
proposal is admitted.

Key attack patterns:
- Deletion Test
- Collapse Test
- Leverage Climb
- Boundary Attack
- Feedback / Delay Attack
- Variety Attack
- Cross-Domain Theft
- Five-Year Test
- Explanation Test

---

## 4. Recommended /fix integration (when admitted)

- On design / architecture / structural turns, require the DESIGN_LAW REVIEW block.
- Route the proposal through an Adversarial Minimalism pass before acceptance.
- Keep design_law strictly below absolute rules so it can never authorise data
  loss, contract breakage, or unverified claims.

---

## 5. Non-goals of this proposal

- No edit to `MASTER/constitution.yml` in this PR.
- No change to `/fix` runtime behaviour.
- No change to RAILS, OPENBSD, STUDIO or BIZ in this PR.
- No claim that the design_law has been adopted.

---

## 6. Review guidance

- Treat this as a design proposal, not an instruction to merge into the
  constitution.
- Prefer the smallest possible later change that admits only the iron core
  first, then the rest.
- Any later constitution edit must itself survive the deletion test and
  produce a clear before/after diff of the law surface.

---

## Source

Developed in conversation 2026-12-09 under the Brutal Ultra-Minimalism
constitution workstream. All concrete artifacts (design_law block, reviewer
prompt, /fix protocol notes) remain available for extraction when an item
is admitted.
