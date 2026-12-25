# MASTER /fix council — the Pluribus particle family, manual pass

Date: 2026-12-26
Scope: the four surfaces named in the lineage question — brgen's wordmark
particle resolve, Amber's mannequin, brgen's Playlist audio visualizer and
Dating's splash heart — with `RAILS/master/particles.js` present as the
reference implementation, not a subject.
Constitution: main; laws applied — REINISCH, PARTICLE_IDENTITY, MOTION,
TRUTHFUL_INTERFACE, plus the perceptual and resilience seats.
Method: manual council. Every finding is answered by multiple written-out
candidate solutions, one cherry-picked with the reason the alternatives
lose, implemented in the same pass, verified against the suites, and
committed per surface.

## Lineage ruling (the question that opened the pass)

One stipple family, deliberately: `__shared/design_tokens.yml` codifies the
grammar (`pluribus: many discrete carriers`, `unum: one coherent readable
form`) and the reference policy — Pluribus is studied for collective
emergence, travelling signal, stipple density and motion timing only, never
its wordmark or exact paths. MASTER's face is the canonical descendant
(documented in `RAILS/master/README.md`: inspired by Joey Reinisch's
Pluribus titles). The mannequin shares the fixed count (3,800) and the
identical `hash01` seed function on purpose; the visualizer's header names
itself "kin to MASTER's face and Amber's mannequin". Two surfaces are NOT
wholesale Pluribus descendants: the Playlist tunnel's five-second opening
pen is the operator's codepen, and the Dating heart's artwork is the
operator's recovered screenshot — the family contributes only the stipple
finish ("the contour is stippled, not glowing"). The marketplace smileyface
logo is a different lineage again: the operator's own anime.js pens, no
particles.

## Seats, verdicts, dispositions

### brgen wordmark particle resolve (`_brgen_core_shell.scss`) — 2 findings, both fixed

**W1 · MOTION — FAIL → fixed (commit 56dffc0).** Reduced motion set
`animation: none`, which also discards the keyframes' `both` fill; the
span's base `opacity` is 1, so motion-sensitive readers got the
full-strength dot field while everyone else sees it settle at 0.46. The
reduced-motion rule now pins `opacity: 0.46`.
- Candidates: (a) pin `opacity: 0.46` in the reduced-motion block;
  (b) run the animation at `0s` duration instead of `none` (the fill lands
  on the 100% frame); (c) hide the overlay under reduced motion entirely.
- Cherry-pick: (a). It states the intent — hold the run's resting end state
  — in one declaration, and matches the doctrine MASTER and Amber use
  (hold the pose, keep the field). (b) relies on fill-mode semantics where
  `none` was clearly meant, and (c) diverges from that doctrine by removing
  the identity treatment for exactly the readers most sensitive to motion.

**W2 · resilience / progressive enhancement — FAIL → fixed (same commit).**
The overlay depended on `-webkit-background-clip: text` +
`-webkit-text-fill-color: transparent` with no guard: a browser without
the property paints an unclipped 3px dot grid over the mark's box and the
duplicate label again on top of the live wordmark.
- Candidates: (a) base `display: none`, full styling inside
  `@supports ((-webkit-background-clip: text) or (background-clip: text))`;
  (b) feature-detect in JS and only inject the span when supported;
  (c) accept the risk (all evergreen engines qualify).
- Cherry-pick: (a). CSS-only, mirrors the `@supports (mask-composite:
  intersect)` idiom the dating splash already uses, and degrades to the
  crisp wordmark — which the comment already calls "the permanent identity
  and the accessible name". (b) adds controller machinery the conditional
  already provides; (c) bets the brand mark on a user-agent survey.

Verification: the partial compiles standalone (with the shared load path)
and the output carries `display: none`, the `@supports` block, and the
reduced-motion pin (`animation: none; opacity: 0.46`); 8 runs / 118
assertions in `logo_placement_test.rb` including new assertions on the
guard and the pin.

### amber mannequin (`mannequin_controller.js`) — clean read, one hardening

REINISCH / PARTICLE_IDENTITY / MOTION all PASS on a full read: fixed count
3,800 with the count guard that throws on drift; the shared hash; one
persistent field; coherent wave, no frame-random; reduced motion holds
phase 0 and hides the toggle; IntersectionObserver + visibilitychange +
carousel focus all pause the 83 ms tick; DPR clamped to 2; fill colour
from CSS. The 2026-12-17 particle critique's PASS stands.

**M2 · pointer/performance — note → hardened (commit 55d1c6c).** The
pointer tracker never calls preventDefault, so both listeners are now
`{ passive: true }` — the scroll-blocking candidate risk is closed at
zero behavioural cost. Rejected alternative: doing nothing (the seat's
point is that a listener's cost is decided before the first event fires).

Verification: `node --check` clean; amber home/guest/silhouette suites
24 runs / 217 assertions / 0 failures.

### brgen playlist visualizer (`playlist_brgen_visual.js`) — 2 findings, both fixed

**P1 · battery/performance — FAIL → fixed (commit 40b4051).** The tunnel's
keep-alive loop called `render()` every frame even when `update()` had
bailed out on a still engine — reduced motion before the first play, or a
paused picture — so the reader paid a clear-and-repaint of up to 46,000
marks sixty times a second to see the same picture.
- Candidates: (a) dirty flag in the engine — `pose()` raises it,
  `render()` paints a still engine only when it is up;
  (b) gate `render()` in the tunnel loop on `visualEngine.still`;
  (c) stop the rAF entirely while still, restart on state change.
- Cherry-pick: (a). The engine owns stillness (`paused`, `reducedMotion`,
  `played` all live there), resize and mode shifts already funnel through
  `pose()`, so one flag covers every dirtying path. (b) leaves the first
  frame unpainted for reduced-motion readers (still is true from
  construction) and splits stillness logic across two files; (c) re-opens
  the dead-loop failure class the loop's own comment documents
  ("requestAnimationFrame is never rescheduled once an exception unwinds").

**P3 · resilience — FAIL → fixed (same commit).** `webglcontextlost` was
unhandled: a lost context painted nothing forever, silently.
- Candidates: (a) refactor the init-failure clone-and-2D path into
  `#abandonGL()` and call it from a contextlost listener;
  (b) `event.preventDefault()` and chase a GL restore;
  (c) accept the freeze (audio continues).
- Cherry-pick: (a). The correct recovery already existed in the file —
  GL contexts are exclusive per element, so the 2D fallback needs a fresh
  canvas — and reuse beats a second mechanism. (b) chases a restore the
  page then has to detect and re-init shaders for, strictly more machinery
  for a rarer outcome; (c) trades a live-but-degraded picture for a dead
  one. Accepted remainder: touch listeners bound to the original canvas
  die with the swap, so canvas touch-reactivity ends while audio, the
  transport bar and document-level mouse/key work — an emergency path
  strictly better than a frozen picture.

Kept deliberately (TRUTHFUL_INTERFACE): the 50 ms `publishVisual`
heartbeat still publishes silence with `confidence: 0` — that is the
truthful "nothing is playing" signal, not noise to be gated.

Verification: seven behavioral tests in
`RAILS/test/playlist_visual_still_render.test.mjs` run the real module in
node (the importmap bare specifier staged to a relative path): first paint
under reduced motion; rest after it; resize dirties once then rests; play
wakes; pause rests and real unpausing repaints; full motion never rests;
context loss swaps canvases, paints through the 2D path, and obeys the
still gate there too; destroy stays quiet on both paths. 7/7 pass, plus
the existing `particle_hash.test.mjs` 5/5.

### brgen dating heart (`_dating_splash.scss`, splash ERB, controller) — clean

All seats PASS, no code change. MOTION: reduced motion sets
`--heart-trail-duration: 0s`, which lands the 4.6 s pass on its final
frame — the same silhouette the no-JS `css-doodle:not(:defined)` mask
paints. Progressive enhancement: static mask first paint, `@supports
(mask-composite: intersect)` adds the stipple finish, lazy css-doodle
import cached behind one promise. Motion discipline: a single 4.6 s pass,
no infinite animation (test-asserted), decorative node `aria-hidden`.
Pointer: horizontal-swipe-to-start with `touch-action: pan-y pinch-zoom`
kept for the browser, `isPrimary` and button guards, cancel handled.
Contrast: the measured ink choices (5.62:1 / 6.05 / 9.42) are recorded in
the file and hold. Lineage, recorded so no later pass "fixes" it: the
artwork is the operator's recovered screenshot; the family contributes
the stippled contour only.

### master face (reference) — out of scope

The December 6 geometry is the family's reference implementation and the
contract tests pin it (`particle_identity_contract_test.rb`,
`particle_hash.test.mjs`, `PRESERVE_FIRST` call sites). Re-reviewing it
was not in scope; its hash contract was re-run as regression cover for
the family edits: 5/5.

## Verification ledger

- node: 7 new + 5 existing behavioral/contract tests, all pass.
- brgen: `logo_placement_test.rb` 8 runs, 118 assertions, 0 failures.
- amber: home controller + guest front page + garment silhouette,
  24 runs, 217 assertions, 0 failures.
- sass: the edited partial compiles (shared load path) and the compiled
  block carries the guard, the nesting and the 0.46 pin.
- Note for the next pass: `app/assets/builds/application.css` is
  git-ignored, and a full-tree compile needs the `__shared` stylesheets on
  the sass load path — `dartsass:build` as wired today is a silent no-op
  (no build config registered), which is why standalone compilation was
  used as the check.

## Residuals

- Push: the PAT used earlier was never persisted (by design), so commits
  56dffc0, 40b4051 and 55d1c6c sat briefly on local `main`; with fresh
  credentials supplied they are pushed as `043501a..9a1e6c2`.
- Canvas touch-reactivity after a GL context-loss swap (see P3).
- MASTER face remains the untouched reference; any change there is a
  PRESERVE_FIRST event, not a council cleanup.
- Disposition method codified as `COUNCIL_DISPOSITION` in constitution
  v1.8.1, so this pass's working rule is law, not habit.
