# Use-case critique session — Cluster E (Perceptual & media integrity)

2026-12-20. Fifth and final cluster session of the campaign in
`use_case_critique_campaign_20261220.md`. Focus: semantic and perceptual
judgment against particle face motion & latency, Dilla / TRYM listening
quality, and Selfie / LoRA consent & likeness.

Structured critique. Real-device timing, listening evidence, and human
consent/likeness review remain the acceptance path. Nothing is closed.

## Seats engaged

User Advocate · Film Editor · Accessibility · Performance · J Dilla Theorist ·
Electronic Music Producer · Sound Engineer · Label Executive · Ethics & Policy ·
Photographer · Security · Skeptic

## E1 — Particle face motion & latency

**Source observations**
- Particle face and microphone-driven motion appear across capability leads
  and prior STUDIO / face work; real-device latency and multi-face / no-face
  behaviour have historically been listed as open.
- Postpro `motion.rb` recovers in-process video grading with deterministic
  grain, rational frame rates, and bounded runtime; shutter-angle treatment
  remains future work; tests are authored but host execution is required.
- Reduced-motion and explicit user-gesture audio start are called out in
  Dilla surface docs as requirements.

**Persona pressure**
- **User Advocate / Film Editor:** Does motion remain semantic (expression,
  attention, turn-taking) under load, or does it degrade into decorative
  noise or lag that breaks the illusion of presence?
- **Accessibility / Performance:** Reduced-motion preferences and real-device
  latency (microphone → animation) are first-class. A path that only works
  on a fast desktop with a single face is not acceptable.
- **Skeptic:** Lab or fixture captures are not real-device proof. Multi-face
  and no-face edge cases must be part of the evidence, not afterthoughts.

**Evidence gap:** Real-device capture + timing (microphone latency, frame
delivery under load, reduced-motion path, multi-face / no-face). Source
presence of motion pipelines is not perceptual proof.

**Next:** Device captures under specified conditions; Performance +
Accessibility + Film Editor ballot on the same material.

## E2 — Dilla / TRYM listening quality

**Source observations**
- Dilla engine has session, quality, and provenance JSON; HTML surface;
  melody demo assets; arc form with phase targets recorded as heuristics,
  not measured listener preferences.
- README is explicit: final listening evidence is required; reduced-motion
  checks and user-gesture audio start are part of the surface contract;
  quality JSON and seeds do not establish musical quality, rights, or consent.
- Prior backlog listed listening evidence and device-presence journeys as
  still open.

**Persona pressure**
- **J Dilla Theorist / Electronic Music Producer:** Does the timing breathe,
  or is everything quantised to death? Is there pocket, or only correct
  subdivision?
- **Sound Engineer / Label Executive:** Does the mix survive small speakers
  and true-peak reality? Would this survive a playlist DSP and still feel
  like a single, or is it a technical loop?
- **User Advocate:** First interaction must respect user-gesture audio start
  and reduced-motion; autoplay or motion that ignores preference fails.

**Evidence gap:** **Listening** evidence on real playback paths (including
small speakers / phone). Quality JSON and provenance are necessary but not
sufficient. Reduced-motion and gesture-start must be demonstrated, not only
documented.

**Next:** Listening sessions with the named seats against current renders;
explicit reduced-motion and gesture-start checks; do not accept on code or
JSON inspection alone.

## E3 — Selfie / LoRA consent & likeness

**Source observations**
- Selfie README leads with consent, likeness, and source rights before
  rendering or uploading. Subject datasets, consent evidence, model versions,
  and likeness reviews are kept separate.
- `consent.example.yml` and `consent.rb` exist; editorial review gate is
  fail-closed (REVIEW_BLOCKED without provider); ArcFace cosine under
  `likeness` in ledger requires separate likeness-review consent and
  holdout set; cosine < 0.55 is FAIL.
- Repligen: LoRA upload/training require subject owner and must pass
  subject-specific consent and source-rights checks before private media
  leaves the workstation; runtime must not infer permission from file
  presence or prior approval.
- Private media stays out of the public repo unless explicit operator
  publication approval is recorded.

**Current-revision gate evidence (2026-12-20)**
- The consent, approval-decay, provenance, spend and gallery contracts passed
  off-host: 57 runs, 215 assertions, zero failures/errors/skips. They verify
  action-specific generation, training, retention, likeness-review,
  publication and distribution permissions; private owner-only evidence;
  fail-closed gallery manifests; consent revocation; and no provider request
  before consent.
- Review, training, command-line, IdeaPicture and SelfieSeries contracts passed:
  153 runs, 647 assertions, zero failures/errors/skips. Paid training remained
  blocked without an explicit spend approval, and completed training remained
  `TRAINED_NEEDS_LIKENESS_REVIEW` rather than self-approving.
- No private subject record or media was admitted and no provider request or
  paid action ran. Human likeness and publication judgment therefore remains
  **INCONCLUSIVE**.

**Persona pressure**
- **Ethics & Policy / User Advocate:** Is consent action-specific and
  durable (this subject, this use, this model version), or can a broad prior
  approval silently cover a new training or publish step? Can the subject
  review likeness before publication?
- **Photographer / Security:** Likeness scoring (ArcFace) is local and
  free when prerequisites exist; without them the state is correctly
  INCONCLUSIVE. Generation references must not be reused as review evidence.
- **Skeptic:** Example consent YAML and fail-closed gates are strong design;
  they are not proof that every paid path and every export path enforces
  them under concurrency or partial failure.

**Evidence gap:** Consent ledger + human likeness review on a real subject
path; confirmation that every paid and export path hits the same gates;
no inference of permission from file presence. Fixtures and stubs prove
neither paid transactions nor likeness acceptance.

**Next:** Walk one full subject path (consent → train/package → render →
likeness review → publish decision) with Ethics + Photographer seats;
record every gate hit and every INCONCLUSIVE.

## Cross-cutting semantic observations

1. **STUDIO is unusually honest in docs** about what does *not* count as
   evidence (seeds, quality JSON, fixtures, local stubs). That honesty must
   continue to govern acceptance, not only README language.
2. **Listening and motion are perceptual by definition.** Code and JSON
   cannot close E1 or E2.
3. **Consent is the load-bearing invariant for Selfie/LoRA.** Action-
   specific, durable, and enforced on every exit path (including paid and
   export) is the bar; example files are scaffolding, not proof.
4. **Reduced-motion and user-gesture audio start** appear in multiple
   surfaces and should be treated as a shared perceptual law, not a
   per-demo courtesy.
5. **No device or human completion claims.** Off-host browser evidence narrows
   E1 and E2 below. Device timing, listening and subject review remain open.

## Off-host execution evidence — 2026-12-20

- **E1:** [c843cfe](https://github.com/anon987654321/pub6/commit/c843cfede06982cde9717d32497665c5a981a8cd)
  lets the existing face contract use an explicitly installed Chromium.
  Chromium 156 passed WebGL layouts at 1280×800, 390×844 and 320×568 while
  exercising breathing, input response, session restoration and recovery.
  This is rendered browser evidence, not microphone latency or real-device
  acceptance.
- **E2:** The current exact Dilla page passed `trym_browser_test.mjs` twice in
  Chromium 156 at 390 and 1280 px over file and HTTP origins. Autoplay was
  launched with `user-gesture-required`; Play started audio, reduced motion
  hid the visualizer, pause returned the output gate to silence, and every
  path produced measured voices with no invalid samples. The render pass
  measured 15.60 s, -7.62 dBFS peak, -17.15 estimated LUFS, 0.391 stereo
  correlation, no clipping and no invalid samples. These measurements do not
  replace the required human listening session.
- **E3:** Current-revision fail-closed gates passed 210 runs and 862
  assertions across consent, provenance, spend, gallery, review, training,
  command-line, IdeaPicture and SelfieSeries paths. No real subject or private
  media was admitted; no provider request or paid action ran. Human likeness
  and publication acceptance remain INCONCLUSIVE.

## Required follow-ups (in order)

1. Real-device face motion/latency captures under load and multi-face / no-face
   conditions, building on the off-host reduced-motion browser pass (E1).
   multi-face / no-face (E1).
2. Listening sessions on current Dilla/TRYM renders with the music seats;
   the off-host gesture-start and reduced-motion checks are complete (E2).
3. Full private-subject consent → likeness → publish-decision walk with Ethics
   and Photographer (E3). The synthetic exit-path gates are green; only a real
   subject record and human review can supply the remaining evidence.
4. Persona ballots against the above; feed into `/fix` and standing intents.
5. Promote durable findings (especially shared reduced-motion / gesture-start
   and consent durability) into standing intents that name their evidence
   class.

## Status

Cluster E now has off-host rendered face and Web Audio evidence. Real-device
timing, human listening and subject review remain correctly gated and
INCONCLUSIVE. Mechanical form was not the subject of this session.

---

## Campaign close-out note

With this log, all five clusters (A–E) of the use-case critique campaign
have structured semantic sessions on record. No use-case row is closed. The
operating rhythm shift is complete: mechanical form is background; semantic
and perceptual critique against real use cases is the primary work. The next
productive step is no longer “another cluster” but **evidence production**
(captures, visual_candidates, listening sessions, isolation tests, consent
walks) against the highest-leverage rows already opened.

