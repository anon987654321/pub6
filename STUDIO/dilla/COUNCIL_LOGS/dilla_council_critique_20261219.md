# MASTER /fix council critique — STUDIO/dilla

Scope: `STUDIO/dilla/**` (working tree on top of `b4f8012`).
Session type: manual council critique. Native `/fix` was not admitted in this
sandbox (no Ruby, Chrome or model admission); the protocol was run by hand and
is reported as manual, not as a native receipt.

Seats consulted by synthesis: Architect, Maintainer, QA Engineer, Security,
Skeptic, Performance.

## Change under review

- `data/grooves.json` — shared per-lane pockets: `dilla_classic`,
  `laid_back`, `broken`, `knock`, `evening_canon`, `club_straight`, aliases.
- `dilla.rb` — loads and merges the shared pockets; adds per-lane
  `quantize_strength` / `soft_quantize`; injects seeded ghost notes for
  pockets that request them; adds `Master.degrade!` for the non-club master;
  version 4.7.0.
- `dilla.html` — `DILLA_GROOVES.dilla_classic`, `DILLA_LANE_SWING`,
  `DILLA_LANE_Q`, `softQuantizeSeconds`, and a `dilla_classic` ghost trigger.
- `README.md` — v4.7 pocket section.

## Findings and disposition

1. **QA — HTML note time double-counted the step offset.** The first draft
   added `stepIdx * sixteenth` to `baseTime`, which already contains the step
   time. `trym_events_test.mjs` caught it as `voice order kick`.
   **Fixed:** soft quantize now operates on the swing offset only.
   **Evidence:** `node test/trym_events_test.mjs` exits 0.

2. **Maintainer — hat ghosts were rendered as snare ghosts.** Ruby injected
   every ghost as `:ghost`, so a hat pre-hit became a snare. **Fixed:** the
   injected lane is `:ghost` for a snare source and `:hats` for a hat source,
   with a lower velocity for hats.

3. **Skeptic — the HTML classic table and the Ruby nudge were two different
   numbers.** The static `DILLA_GROOVES` table started at zero while Ruby
   applied a non-zero nudge. **Fixed:** `DILLA_GROOVES.dilla_classic` now
   carries the same nudge + drag values as the Ruby profile, and the
   redundant `DILLA_LANE_NUDGE` table was removed. The static parity check in
   `trym_defaults_test.rb` therefore sees the same late value it would for
   the other pockets.

4. **Architect — shared JSON is not yet the only source.** Ruby reads
   `data/grooves.json`; the browser carries a hand-maintained table. This is
   acceptable for a standalone page but is a drift risk. **Residual:** add a
   generated browser table or a parity test for every pocket.

5. **Security — no new trust boundary.** `grooves.json` is static repository
   data; no network input, shell interpolation or credential path was added.
   **PASS.**

6. **Performance — bounded work.** Ghost injection is one pass over the drum
   events; soft quantize is O(1) per hit; `degrade!` is one pass over the
   master buffers. No unbounded loop or new allocation per sample beyond the
   existing master stage. **PASS.**

7. **QA — regression isolation.** Existing pockets keep their values because
   `grooves.json` merges under the catalogue (`extra.merge(existing)`), and
   `soft_quantize` returns the input when a lane has no strength. Ghost notes
   and degrade run only when the pocket sets `ghost_notes` / `degrade`.
   **PASS by inspection; full Ruby suite not run in this sandbox.**

## Checks run

- Ruby parse/compile of `dilla.rb`: Ripper and `RubyVM::InstructionSequence`
  OK under the local Ruby-WASM harness.
- `Groove#soft_quantize` unit check under Ruby-WASM: PASS.
- `node test/trym_events_test.mjs`: PASS (event order, determinism, MIDI,
  archive, clock and graph checks).
- `node test/trym_worker_test.mjs`: 4/4 PASS.
- `data/grooves.json`: JSON parse OK; merge preview shows `dilla_classic`
  added and `dilla_shadow` unchanged.

## Residuals / not claimed

- Native `/fix` execution and a full `MASTER`/`RAILS`/`STUDIO` Ruby test run
  were not possible here (no Ruby/Chrome). Do not read this as a native
  receipt.
- The rename to `engine.rb` / `app.html` / `catalogue.json` / `theory.json` /
  `archive.json` was **not** applied. It would touch `MASTER`, the test suite
  and the README; it belongs in its own change with the full suite.
- Micro-chop sequencer and short-form hard-cut mode remain process sketches,
  not completed features.
- Browser/Ruby parity is manual; the shared JSON is the intended source but
  the HTML table is still a copy.

## Verdict

**PASS (manual, scoped)** for the v4.7 timing surface reviewed here:
per-lane pockets, soft quantize, seeded ghosts, degrade hook, and the browser
lane tables. **INCONCLUSIVE** for a full-engine quality claim until the Ruby
suite and a real render are run.
