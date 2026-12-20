# Standing intents — design-council capture list (A2, A3, C3)

2026-12-20. Promotes the highest-leverage **rendered** rows from the use-case
critique campaign into standing intents with explicit evidence classes.

Source: `use_case_critique_campaign_20261220.md`, sessions A and C, and
RAILS design-council follow-ups at `1eaa737a` (rows 1, 10, 17–18).

These intents do **not** accept wireframes or ERB structure as proof.
Each closes only under the named evidence class.

---

## SI-A2 — Front-page selection (design-council row 1)

**Product intent:** "Discover and participate in local life."

**Question:** Where does the eye land on first visit? Does the selection
hierarchy serve discover + participate, or organisational convenience
(equal weight to every vertical)?

**Personas:** Graphic Designer, Web Designer, Product Strategist, User Advocate.

**Evidence class:** **Rendered** blind candidates under AESTHETIC_CONVERGENCE
via `MASTER/lib/master/visual_candidates.rb`.

**Acceptance:**

1. Capture current unauthenticated front page for ≥2 city apexes (control).
2. Produce 3–5 candidate layouts that vary primary optical stop (local life
   signal, join, listen, vertical grid).
3. Independent reviewer ballots; reciprocal comparison; no landing on a
   single model’s preference.
4. Record ballot + chosen candidate (or “no change”) in a dated council log.
5. Source change, if any, only after (4).

**Non-acceptance:** Source inspection of `home_controller` / layouts alone;
single-screenshot operator taste.

**Owner:** RAILS (surface) + MASTER (visual_candidates machinery).

---

## SI-A3 — Compact Playlist player (design-council row 10)

**Product intent:** "Listen to and discover music" while remaining secondary
on non-Playlist pages (especially home / cold-start).

**Question:** Does the compact player preserve listening continuity and
essential control without becoming a generic media widget? Does timing/feel
survive the reduction?

**Personas:** Web Designer, User Advocate, Electronic Music Producer, Film
Editor, Accessibility.

**Evidence class:** **Rendered** compact vs full player states + short
**listening** sample on the compact surface + keyboard/screen-reader check.

**Acceptance:**

1. Captures of compact player on home and one other vertical (playing and
   idle).
2. Capture of full player for the same track (control).
3. Listening sample through the compact surface (not only code paths).
4. Accessibility pass on transport controls (reachable, state announced).
5. Ballots from the named seats; council log; source change only after.

**Non-acceptance:** Presence of `playlist_player_controller.js` or dock code;
JSON quality metrics without listening.

**Owner:** RAILS Playlist engine + MASTER visual/listening evidence path.

**Coupling:** A3 interacts with A1 (cold-start). A weak compact player on
home harms first-session local life + music discovery together.

---

## SI-C3 — Amber destinations + remembered start (rows 17–18)

**Product intent:** "Decide what to wear."

**Questions:**

- Do a reduced set of destinations (e.g. Today / Wardrobe / Discover, or the
  minimal set that still covers the job) beat the current graph without
  losing the primary job?
- Does remembered start respect INTERACTION_CONTINUITY without trapping the
  user or leaking preference on shared devices?

**Personas:** User Advocate, Web Designer, Product Strategist, Graphic
Designer, Ethics & Policy.

**Evidence class:** **Rendered** IA candidates + **session continuity**
journeys (return visit, shared device, explicit reset).

**Acceptance:**

1. Map current Amber destinations against the job “decide for today.”
2. Candidate IA that reduces destinations while keeping that job default.
3. Rendered captures of current vs candidate primary paths.
4. Continuity journeys: return visit restores useful context; shared device
   does not leak; reset is obvious and complete.
5. Ballots including Ethics on remembered start; council log; source only after.

**Non-acceptance:** Controller/view inventory as proof of good IA; remembered
guest code without continuity captures.

**Owner:** RAILS Amber + MASTER visual_candidates; INTERACTION_CONTINUITY is
already constitutional law.

---

## Shared operating rules for these intents

1. Mechanical floor stays green; these intents are semantic/perceptual work.
2. `visual_candidates` under AESTHETIC_CONVERGENCE is the prescribed path for
   every **Rendered** row.
3. Full persona chat logs remain required when council ballots run.
4. Rejections feed `/fix` as `@council_feedback`.
5. No intent is closed by this document; each starts open with a clear bar.

## Related residuals not promoted here

- A1 cold-start journey (browser captures — promote when capture tooling is
  scheduled).
- C1/C2 Marketplace/Takeaway comparison and cost-first (same capture machinery;
  promote when A2/A3/C3 are in flight or done).
- B1 Dating personality-led (row 13) — parallel rendered hierarchy work.

## Status

Three standing intents recorded. Capture and ballot work remains. No pixel
proof is claimed by this log.
