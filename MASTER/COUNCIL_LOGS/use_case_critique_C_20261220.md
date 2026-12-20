# Use-case critique session — Cluster C (Transaction & decision)

2026-12-20. Second session of the campaign in
`use_case_critique_campaign_20261220.md`. Focus: semantic and perceptual
judgment against Marketplace comparison, Takeaway cost-first layout, Amber
destinations + remembered start, and optional mannequin interaction.

Structured critique, not a live multimodel ballot run. Full persona chat
logs and rendered candidate comparisons remain required for acceptance.
Nothing is closed.

## Seats engaged

User Advocate · Product Strategist · Pragmatist · Skeptic · Graphic Designer ·
Web Designer · Photographer · Accessibility · Performance · Ethics & Policy

## C1 — Marketplace comparison (design-council row 11)

**Product intent:** "Discover and compare products."

**Source observations**
- Marketplace engine supports place/radius/price filters and `sort=price_low`.
- Buy-box selector tests exist and refuse cross-currency or private-classified
  comparison.
- Listings and stores controllers carry comparison-related paths.

**Current-revision browser evidence (2026-12-20)**
- Chromium rendered the empty Marketplace at 390 by 844 with HTTP 200 and no
  console errors. The first capture found the fixed consent sheet covering the
  only empty-state action by 59 pixels.
- The mobile empty state now omits its decorative stipple and surplus padding.
  A second capture measured the action bottom at 676.6 pixels and the consent
  sheet top at 695 pixels: the action is fully visible with 18.4 pixels clear.
  The stylesheet contract passed 9 runs and 102 assertions.
- This repairs the first-visit obstruction. The database held no realistic
  multi-listing comparison set, so comparison acceptance remains
  **INCONCLUSIVE**.

**Persona pressure**
- **User Advocate / Product Strategist:** Does the comparison surface reduce
  decision cost or increase it? A price-sorted list is not the same as a
  comparison that surfaces the dimensions a buyer actually needs (condition,
  distance, seller trust, delivery).
- **Pragmatist / Skeptic:** Is "compare" implemented as a genuine side-by-side
  or multi-attribute view, or only as sort + filter? If the latter, the
  product-intent verb is overclaimed.
- **Accessibility:** Can comparison be completed keyboard-only and with a
  screen reader without losing attribute alignment?

**Evidence gap:** **Rendered** candidates that actually show comparison (not
only sort). Timed journey for a realistic multi-listing decision. a11y pass
on the same flow.

**Next:** visual_candidates or targeted captures of the current comparison
path vs 2–3 alternative layouts; User Advocate + Skeptic ballot; a11y check.

## C2 — Takeaway cost-first layout (design-council row 12)

**Product intent:** "Find suitable food quickly."

**Source observations**
- Takeaway lives under the marketplace engine; order, allergen, group-order,
  and payment tests exist.
- Restaurant show views and cuisine/allergen handling are present.

**Current-revision browser evidence (2026-12-20)**
- Chromium rendered the empty Takeaway first visit at 390 by 844 with HTTP 200
  and no console errors; navigation, search, suitability copy and the kitchen
  onboarding action were visible.
- The off-host database contained no kitchens or menu prices. Cost-first,
  allergen and timed suitable-choice acceptance therefore remains
  **INCONCLUSIVE**, not a plateau.

**Persona pressure**
- **User Advocate / Product Strategist:** Cost-first can serve "quickly" only
  if suitability (cuisine, allergens, distance, open-now) remains visible at
  the same decision moment. If cost buries suitability, the intent is
  inverted.
- **Performance:** Time-to-suitable-choice matters more than time-to-first-
  byte. A layout that forces extra taps to discover allergens or opening
  hours fails the intent even if it is fast to paint.
- **Skeptic:** Is there any measured evidence that cost-first improves
  suitable-choice rate, or is it an aesthetic preference?

**Evidence gap:** **Rendered** cost-first vs suitability-first (or balanced)
candidates + timed journey to a complete suitable order. Allergen and
open-now visibility must be part of the capture, not assumed.

**Next:** Captures of current Takeaway list/show under realistic constraints
(allergen, distance); ballot on whether cost-first helps or harms the intent.

## C3 — Amber reduced destinations + remembered start (rows 17–18)

**Product intent:** "Decide what to wear."

**Source observations**
- Amber has rich wardrobe, outfit, analytics, gap, and AI suggestion machinery.
- Views include home, items, outfits, declutter, demo_wardrobe, planned_outfits.
- Remembered guest / session handling exists in the cable connection.
- INTERACTION_CONTINUITY is already a constitutional law.

**Persona pressure**
- **User Advocate / Product Strategist:** Do "Today / Wardrobe / Discover"
  (or the current equivalent set) cover the job of deciding what to wear, or
  do they fragment it into catalogue management, social, and AI experiments?
  A reduced set only wins if every destination is necessary for the job.
- **Web Designer / Graphic Designer:** Does the information architecture make
  the primary job (decide for *today*) the default path, or does the user
  have to reconstruct it from Wardrobe + Outfits + Weather + AI?
- **Skeptic / Ethics:** Remembered start (row 18) must respect
  INTERACTION_CONTINUITY without trapping the user in a stale context or
  leaking preference across shared devices. Consent and clear reset matter.

**Evidence gap:** **Rendered** IA candidates that test a reduced destination
set against the current graph; session-continuity captures (return visit,
shared device, explicit reset). Source structure of controllers/views cannot
close either row.

**Next:** visual_candidates for destination reduction; continuity journey
captures; User Advocate + Ethics ballot on remembered start.

## C4 — Optional mannequin interaction (design-council row 19)

**Source observations**
- README and demo seeder reference a mannequin that wears garments; studio
  photograph and four-look presentation exist.
- Visibility policy gates remix and marketing use.

**Persona pressure**
- **Graphic Designer / Photographer:** Is the mannequin a better decision aid
  (proportion, layering, colour) or a decorative extra that competes with the
  garment photographs?
- **User Advocate / Accessibility:** Does interaction require fine pointer
  control? Can the same decision be reached without the mannequin?
- **Pragmatist:** If the mannequin is optional, is the non-mannequin path
  first-class, or a degraded fallback?

**Evidence gap:** **Rendered** with and without mannequin on the same outfit
decision task; a11y check on the interactive path; short user-task success
comparison. Presence of mannequin code is not perceptual proof.

**Next:** Captures of outfit decision with/without mannequin; Accessibility +
Photographer ballot.

## Cross-cutting semantic observations

1. **Product-intent verbs are stronger than the current UI language.**
   "Compare", "find suitable quickly", and "decide what to wear" set a high
   bar. Sort-by-price, catalogue browsing, and multi-destination wardrobe
   management may be necessary but are not sufficient for those verbs.
2. **Several design-council residuals sit inside this cluster** (11, 12,
   17–19). They are perceptual by constitution; source work cannot close them.
3. **Amber’s depth is both strength and risk.** Analytics, gap detection, AI
   suggestions, and visibility policy are serious. The risk is that the
   primary job (decide for today) is diluted across many capable surfaces.
4. **Takeaway suitability signals (allergens, open-now, distance) must remain
   co-visible with cost** or the cost-first experiment fails the intent even
   if it wins a pure price metric.
5. **No completion claims.** All four rows remain open with explicit
   evidence classes.

## Required follow-ups (in order)

1. Seed a realistic multi-attribute listing set and capture comparison, not
   only sort (C1). The empty first-visit action obstruction is repaired.
2. Seed kitchens and menus, then capture Takeaway list/show under allergen +
   distance constraints; cost-first vs suitability-balanced candidates (C2).
3. Amber destination-reduction candidates + return-visit / shared-device
   continuity captures (C3).
4. Outfit decision with vs without mannequin (C4).
5. Full persona ballots against the captures; feed into `/fix`.
6. Promote durable semantic findings (especially intent-vs-UI mismatches)
   into standing intents that name their evidence class.

## Status

Cluster C critique opened. Semantic pressure applied to transaction and
decision surfaces. Perceptual rows remain correctly gated on renders and
journeys. Mechanical form was not the subject of this session.
