# Proposals from particle design-system critique

Source: [PARTICLE_CRITIQUE.md](PARTICLE_CRITIQUE.md) (2026-12-17).
Rule: every non-PASS finding yields at least one actionable proposal;
PASS findings may yield hardening or documentation proposals only.

---

## Finding 1 — MASTER face PASS

No defect. Optional hardening only.

### Proposal 1.1 — Shared particle contract test (optional)
**Owner:** RAILS/master  
**Problem:** Compliance is source-reviewed, not mechanically checked.  
**Proposal:** Add a small Node contract that asserts `particles.js` exports or contains: fixed count 3800, no `blur`/`shadowBlur`/`filter` in draw path, ground `#080808`, and reduced-motion branch present in `index.html`.  
**Effort:** S  
**Evidence required:** `node --test` green; no change to rendered identity.  
**Decline if:** Operator prefers visual regression only.

### Proposal 1.2 — Document frame budget in OPERATOR (optional)
**Owner:** RAILS/master README / MASTER OPERATOR  
**Proposal:** One line stating measured target intervals (32 ms active / 83 ms rest) are scheduling targets, not battery claims (already in README; mirror in OPERATOR if missing).  
**Effort:** XS

---

## Finding 2 — Amber mannequin PASS

No defect. Optional hardening only.

### Proposal 2.1 — Particle-count assertion in mannequin contract
**Owner:** RAILS/amber  
**Problem:** Count 3800 is emergent from profile math; a future edit can drift.  
**Proposal:** In `mannequin_controller.js` (or a co-located test), assert `mannequinPoints().length === 3800` at module load or in an existing JS contract.  
**Effort:** XS  
**Evidence:** Test fails if body/arm/leg quotas change without intent.

### Proposal 2.2 — Reduced-motion system test for mannequin
**Owner:** RAILS/amber test  
**Problem:** Analytics reduced-motion test exists; mannequin still lacks a browser assertion that phase stays still under `prefers-reduced-motion`.  
**Proposal:** System test with `--force-prefers-reduced-motion`: mannequin canvas draws once; after 500 ms, pixel buffer hash unchanged (or phase attribute stays 0).  
**Effort:** M  
**Evidence:** System test green on CI lane.

---

## Finding 3 — Brgen radio / dating: no particle visualizer

Not a defect today. Future surfaces must inherit the grammar.

### Proposal 3.1 — Brgen particle visualizer brief (when product asks)
**Owner:** RAILS/brgen  
**Problem:** No living particle field; if radio tunnel or dating first screen gains a "living" mark, it must not invent a second material.  
**Proposal:** Before any new particle/canvas mark ships:
1. Fixed count (reference 3800 or a documented subset with same material rules)
2. Hard-edged monochrome stipple; product ground/accent free
3. Motion only from real audio / presence / measured state
4. `prefers-reduced-motion` → still silhouette
5. Cite PARTICLE_IDENTITY (after v1.6.11 lands)
**Effort:** Spec only until product prioritises  
**Gate:** No implementation without the five rules above.

### Proposal 3.2 — Dating splash audit (non-particle)
**Owner:** RAILS/brgen  
**Problem:** Shared docs mention a css-doodle heart / gradient on dating first screen — outside particle grammar but subject to MOTION / TRUTHFUL_INTERFACE.  
**Proposal:** Confirm reduced-motion still state and that motion is not implying false activity; record PASS/FAIL in a short receipt.  
**Effort:** S  
**Evidence:** Browser capture under default and reduced-motion.

---

## Finding 4 — Constitution v1.6.11 not landed

Blocking for formal law; source already matches the intended law.

### Proposal 4.1 — Land PARTICLE_IDENTITY expansion (required)
**Owner:** MASTER  
**Problem:** Shared grammar is implemented but not constitutional.  
**Proposal:** Apply `constitution_v1.6.11.patch` (or full yml) on main:
- Expand PARTICLE_IDENTITY to all particle visualizers
- Refine REINISCH / TRUTHFUL_INTERFACE
- Bump version to 1.6.11
**Effort:** XS (operator git apply)  
**Evidence:** `MASTER/constitution.yml` contains "All particle visualizers" and version 1.6.11.

### Proposal 4.2 — Connector payload limit note
**Owner:** MASTER / tooling  
**Problem:** Agent cannot reliably write ~63 KB constitution via create_or_update_file; branch refs fail.  
**Proposal:** Prefer patch-sized constitution edits (≤ few KB) or operator-applied full file; document in agent notes.  
**Effort:** XS documentation.

---

## Finding 5 — Live rendered acceptance open

### Proposal 5.1 — Visual identity acceptance checklist
**Owner:** Operator / browser  
**Proposal:** One session checklist:
- [ ] MASTER face default + reduced-motion + Motion off
- [ ] Amber mannequin dressed/undressed + reduced-motion
- [ ] No blur/glow in captures
**Effort:** Operator time  
**Closes:** `visual_identity_acceptance` slice for particle surfaces only.

---

## Wiring: critique → proposals (automated step)

### Proposal W.1 — Council output contract
**Owner:** MASTER method / fix loop  
**Proposal:** Every `/fix` council critique receipt MUST end with a `## Proposals` section where:
1. Each finding id maps to ≥1 proposal (or explicit "no proposal — PASS")
2. Each proposal has: Owner, Problem, Proposal, Effort (XS/S/M/L), Evidence required
3. Required proposals are marked; optional hardening is marked optional
4. Proposals are written to `RAILS/*_PROPOSALS.md` or appended to the critique file in the same commit as the critique

### Proposal W.2 — Ledger intake
**Owner:** RAILS/refinements.yml or MASTER/TODO  
**Proposal:** Non-optional proposals with Effort ≥ S enter the backlog as unchecked items with link to the critique. Close only with declared evidence.  
**Current refinements.yml:** empty active ledger — suitable intake point.

### Proposal W.3 — Generator sketch (future automation)
**Owner:** MASTER tooling  
**Proposal:** A small Ruby helper, e.g. `bin/master proposals --from RAILS/PARTICLE_CRITIQUE.md`, that:
- Parses `### Finding` / status lines
- Emits proposal stubs for non-PASS findings
- Does not invent product work for pure PASS without a harden flag
**Effort:** M  
**Not started this pass.**

---

## Priority order (recommended)

1. **4.1** Land constitution v1.6.11 (operator)
2. **2.1** Amber particle-count assert (XS, prevents drift)
3. **5.1** Operator visual checklist
4. **3.2** Dating splash reduced-motion audit when next touching brgen
5. **1.1 / 2.2** Contract tests if CI time allows
6. **3.1** Only when product requests a Brgen particle mark
7. **W.1–W.3** Wire into fix/council template so the next critique emits proposals automatically
