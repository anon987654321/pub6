# Use-case critique session — Cluster A (Discovery & first session)

2026-12-20. First session of the campaign defined in
`use_case_critique_campaign_20261220.md`. Focus: semantic and perceptual
judgment against cold-start, front-page selection, compact Playlist player,
and Maps place understanding.

This log is a structured critique, not a live multimodel ballot run. Full
persona chat logs and rendered candidate comparisons remain required for
acceptance. Findings below are hypotheses with explicit evidence classes;
nothing is closed.

## Seats engaged (registered personas)

User Advocate · Product Strategist · Layperson · Skeptic · Graphic Designer ·
Web Designer · Electronic Music Producer · Film Editor · Accessibility ·
Architect

## A1 — Cold-start feed / first visit to a city

**Product intent:** "Discover and participate in local life."

**Source observations**
- `Brgen::HomeFeed` and the Following fallback exist; README states the page
  labels the fallback when a reader has no follows.
- City is selected by Host (`acts_as_tenant`); shared users/sessions, isolated
  city content.
- Home views and feed compose partials are present; playlist unit can appear
  on the home surface (`_playlist_unit.html.erb`).

**Current-revision browser evidence (2026-12-20)**
- Chromium rendered the unauthenticated Bergen first visit at 390 by 844 and
  1280 by 800 with HTTP 200 and no console errors. The first viewport names
  Bergen in the prompt and primary action, states that guests can post without
  an account, and exposes Feed, Media wall and Messages.
- This proves one city apex and two viewports. A second city and the required
  semantic ballot remain **INCONCLUSIVE**.

**Persona pressure**
- **Layperson / User Advocate:** What does a first-time visitor to e.g.
  `brgen.no` or a city apex actually see in the first viewport without an
  account? Is "local life" legible, or does the surface read as a generic
  social feed? The fallback label helps, but only if it is prominent and
  explains *why* the content is being shown.
- **Product Strategist:** Does the cold-start path optimise for the intent
  (discover + participate) or for engagement metrics that could bury local
  signal?
- **Skeptic:** Is there measured evidence that a new visitor understands the
  city scope within 5–10 seconds? Current receipts do not include that
  journey capture.

**Evidence gap:** Browser journey (unauthenticated, first visit, multiple
city apexes) + semantic ballot. No pixel or timing claim is made here.

**Next:** Capture the unauthenticated first viewport for at least two city
apexes; seat User Advocate + Layperson + Skeptic against the captures.

## A2 — Front-page selection (design-council row 1)

**Already residual:** INCONCLUSIVE under source-never-proves-pixels.

**Persona pressure**
- **Graphic Designer / Web Designer:** Where does the eye land? Is the primary
  action (discover local life / join / listen) the first optical stop, or do
  chrome, secondary modules, or promotional units win?
- **Product Strategist:** Does the selection hierarchy serve the product
  intent or an internal organisational convenience (e.g. equal weight to every
  vertical)?
- **User Advocate:** Can a new visitor answer "what can I do here?" from the
  first screen without scrolling or opening a menu?

**Evidence gap:** **Rendered** blind candidates under AESTHETIC_CONVERGENCE
via `visual_candidates.rb`. Wireframes or ERB structure cannot close this row.

**Next:** Open a visual_candidates run with 3–5 front-page variants + control;
independent reviewers; reciprocal ballots. Do not land a redesign on source
inspection.

## A3 — Compact Playlist player (design-council row 10)

**Source observations**
- Playlist engine has a dedicated player (`playlist_player_controller.js`),
  dock controller, and a home-surface unit (`_playlist_unit.html.erb`).
- Audio and visual JS modules exist (`playlist_brgen_audio.js`,
  `playlist_brgen_visual.js`).
- Embed layout and tunnel support are present.

**Persona pressure**
- **Web Designer / User Advocate:** When the player is compact and secondary
  on a non-Playlist page, does it still communicate "something is playing"
  and allow essential control without expanding into a full vertical?
- **Electronic Music Producer / Film Editor:** Does the reduction preserve
  timing, breathing, and continuity, or does the compact form quantise the
  experience into a generic media widget?
- **Accessibility:** Are transport controls keyboard-reachable and announced
  when state changes?

**Evidence gap:** **Rendered** comparison of compact vs full player states +
at least one listening sample on the compact surface. Code presence of
controllers is not perceptual proof.

**Next:** visual_candidates (or targeted capture) of compact player on home
and one other vertical; short listening check; Accessibility seat on the
same captures.

## A4 — Maps place understanding

**Product intent:** "Understand and explore places."

**Persona pressure**
- **User Advocate / Accessibility:** Can a keyboard-only or screen-reader
  user form a coherent model of a place and move between related verticals
  (events, marketplace, takeaway) that share the place substrate?
- **Architect:** Is the place/POI substrate actually shared, or do verticals
  still carry parallel, drift-prone representations?

**Current-revision browser evidence (2026-12-20)**
- Chromium rendered the Maps root at 390 by 844 with HTTP 200. Twelve Tab
  presses reached, in order, the skip link, brand, search control, vertical
  chooser, place search, list disclosure, OpenStreetMap attribution, menu and
  all three consent actions. The map-tile request was deliberately unavailable
  off-host; the page retained the searchable place-list fallback.
- This is keyboard and failure-fallback evidence, not a screen-reader journey
  or a same-place handoff to another vertical. A4 remains **INCONCLUSIVE**.

**Evidence gap:** Journey (keyboard + screen reader) across Maps → related
vertical for the same place; confirmation that the shared substrate is the
one used at runtime, not only in design docs.

**Next:** a11y journey capture; Architect + Accessibility ballot on the
shared place model.

## Cross-cutting semantic observations from this session

1. **Fallback labelling is a strength** on the cold-start path, but its
   prominence and explanatory power are unmeasured. Semantic critique should
   treat the label as a first-class design element, not an afterthought.
2. **Multiple design-council residuals sit inside Cluster A** (rows 1 and 10).
   They are the highest-leverage perceptual targets; continuing source-only
   work on them is the exact failure mode the campaign was opened to stop.
3. **Playlist appears on the home surface.** That coupling makes A3 (compact
   player) and A1 (cold-start) interdependent: a weak compact player harms
   first-session music discovery; a strong one can carry "local life" into
   sound without leaving the page.
4. **No claim of completion.** Every row above remains open. This session
   only sharpens the questions and the evidence classes.

## Required follow-ups (in order)

1. Capture one additional city apex and run the semantic ballot against both
   first viewports (A1); Bergen mobile and desktop are now rendered.
2. visual_candidates run for front-page selection (A2) under AESTHETIC_CONVERGENCE.
3. Compact vs full player captures + listening sample (A3).
4. Screen-reader Maps → place-linked vertical journey (A4); the Maps root
   keyboard order and missing-tile fallback are now browser verified.
5. Publish full persona ballots against the captures; feed rejections into
   `/fix` as `@council_feedback`.
6. Promote any durable semantic finding into a standing intent or a precise
   backlog entry that names its evidence class.

## Status

Cluster A critique opened. Semantic pressure applied; perceptual rows remain
correctly gated on renders and journeys. Mechanical form was not the subject
of this session.
