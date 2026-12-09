# RAILS — Design Law Application Proposal (2026-12)

Status: **PROPOSAL ONLY**

## Intent

Record how the design_law (brutal ultra-minimalism, systems leverage, cross-domain
transfer) should later be applied inside the RAILS tree once the MASTER design_law
is admitted.

## High-value application points

1. **Make illegal states unrepresentable**
   - Prefer DB constraints + model-level invariants over callback forests.
   - Status enums, money types, state machines that cannot express invalid transitions.

2. **Deletion test on every new concern / job / callback / configuration surface**
   - New surface area must survive “what happens if we simply do not add this?”.

3. **Leverage climb before adding mechanism**
   - Prefer changing a validation rule, naming, or boundary over adding another
     service object, callback, or background job.

4. **Thin controllers, focused models, deep modules**
   - Apply single-responsibility and deep-module thinking ruthlessly.

5. **Cross-domain transfers worth forcing**
   - Type-system thinking → stronger domain models.
   - Poka-yoke → UI and form design that makes the wrong action hard.
   - Negative space / ma → interface density decisions.

## Non-goals of this proposal

- No code changes in this PR.
- No claim that any RAILS app has already been rewritten under design_law.
- Admission of concrete refactors remains per-app, evidence-backed, and subject
  to `PRESERVE_FIRST`.

## Relationship

Depends on (or should be admitted after) the MASTER design_law proposal.
