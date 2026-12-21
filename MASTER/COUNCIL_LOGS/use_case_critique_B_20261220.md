# Use-case critique session — Cluster B (Connection & communication)

2026-12-20. Third session of the campaign in
`use_case_critique_campaign_20261220.md`. Focus: semantic and perceptual
judgment against Dating personality-led prominence, Messenger reliability &
presence, and consent / block / report paths.

Structured critique, not a live multimodel ballot run. Full persona chat
logs and rendered / journey evidence remain required for acceptance.
Nothing is closed.

## Seats engaged

User Advocate · Ethics & Policy · Product Strategist · Skeptic · Reliability ·
Security · QA Engineer · Accessibility · Graphic Designer · Web Designer

## B1 — Dating personality-led prominence (design-council row 13)

**Product intent (related):** "Form meaningful, consensual connections."

**Source observations**
- Dating engine has profiles, likes, matches, prompts, verification, path
  crossings, rewind, and block integration.
- Prompts exist with fixed questions and short answers (max 255).
- Blocks are applied in feed/like/match scopes; blocked users are excluded.
- Verification flow has reviewed_by / review_note and notifications.
- Tests cover identity gate, verification, picks, refinements, path crossings,
  unmatch, likes, home nav.

**Persona pressure**
- **User Advocate / Ethics & Policy:** Does the surface lead with personhood
  (prompts, verification, shared context) or with appearance-first cards?
  Personality-led prominence is only real if prompts and verified signals
  are optically and interactively primary, not buried under photos.
- **Product Strategist / Skeptic:** Is "meaningful, consensual" operationalised
  in the first viewport, or only in secondary flows (verification, report)?
  A pretty card grid with optional prompts is not personality-led.
- **Accessibility:** Can prompts, verification state, and block/report actions
  be perceived and operated with keyboard and screen reader without losing
  the personality signal?

**Evidence gap:** **Rendered** candidates that vary photo-vs-prompt hierarchy;
policy review of consent and harm surfaces on the same captures; a11y pass.
Source presence of Prompt model and verification is not perceptual proof of
prominence.

**Next:** Captures of dating home / card / profile under current hierarchy vs
prompt-forward alternatives; Ethics + User Advocate ballot; a11y check.

## B2 — Messenger reliability & presence

**Product intent:** "Communicate reliably."

**Source observations**
- Messenger engine has conversations, group conversations, messages,
  presences, pins.
- README: direct and group threads, attachments, voice notes, search,
  receipts and expiry; membership and blocks govern access; private does
  **not** imply end-to-end encryption; account erasure clears personal
  content after 30 days while preserving thread structure.
- Presence controller exists; device-presence contract was previously
  receipted as passing unit tests (live device journeys still open).

**Current-revision evidence (2026-12-20)**
- Commit `62baab5` puts an always-visible storage and non-E2E disclosure in
  every conversation header in English and Norwegian.
- The exact-current Messenger view suite passed off-host: 18 runs, 47
  assertions, zero failures/errors/skips. Locale integrity passed: 1 run, 12
  assertions.
- This closes the disclosure source/render contract only. Delayed delivery,
  presence loss and real multi-device behaviour remain **INCONCLUSIVE**.

**Persona pressure**
- **Reliability / User Advocate:** What does the user see when presence or
  delivery fails? Can they distinguish sent / delivered / read / failed
  under partial outage, or does the UI go silent or optimistic in a way that
  erodes trust?
- **Security / Skeptic:** "Private does not imply E2E" is honest in the
  README; is that honesty visible at the point of use, or only in docs?
  Shared-device and session-expiry behaviour under presence must not leak.
- **QA Engineer:** Device-presence contract tests exist; live multi-device
  and failure-injection journeys do not. Unit green is not reliability proof.

**Evidence gap:** Journey + failure injection (presence drop, delayed
delivery, multi-device) and explicit UI treatment of delivery state.
Non-E2E disclosure is now present and controller-render verified; real-device
presence remains operator-dependent.

**Next:** Failure-injection captures or scripted journeys for presence and
delivery states; Reliability + User Advocate ballot; confirm non-E2E
disclosure is visible where it matters.

## B3 — Consent and block/report paths

**Source observations**
- Blocks controller and account_settings blocked-people views exist.
- Dating scopes honour blocks in both directions.
- Feed keeps block/removal/city filters.
- Reports surface exists under shared views; consent language appears in
  commercial/affiliate context in README.
- Account erasure policy is documented (30 days, thread structure preserved).

**Current-revision evidence (2026-12-20)**
- Exact-current block/report controller journeys passed off-host: 28 runs, 97
  assertions, zero failures/errors/skips. They cover block creation and scoped
  removal, blocked two-way sends, hidden composers, report creation against a
  signed message target, report controls on the thread, and moderator access.
- The repository keyboard-reachability contract passed: 12 runs, 30
  assertions, zero failures/errors/skips.
- Commit [`96f1860`](https://github.com/anon987654321/pub6/commit/96f1860918c2aa092535d91ac4bc72d6a3563160)
  adds an append-only event for each new block, lifted block and report while
  keeping report free text out of the wider audit stream. A duplicate block
  press now returns the existing row instead of failing its model uniqueness
  validation; the database unique index remains the race-safe invariant. The
  focused and neighboring suites passed at 26 runs / 141 assertions with zero
  failures, errors or skips.
- Follow-up [`2e62045`](https://github.com/anon987654321/pub6/commit/2e620452a21f2ff70a23d4ffaa11ac6e726a2c23)
  supplies localized summaries for those actions and fixes summary rendering
  from a bare strict-loading audit row. Audit, locale and moderation workflow
  suites passed at 30 runs / 244 assertions with no failures, errors or skips.
- These are durable controller and static accessibility contracts, not a
  screen-reader or real-browser keyboard journey. B3 remains **INCONCLUSIVE**.

**Persona pressure**
- **Ethics & Policy / User Advocate:** Can every party complete consent,
  block, and report flows without dead ends? Is the evidence trail (who
  blocked/reported what, when) durable enough for later review without
  exposing the reporter?
- **Accessibility:** Are block and report actions reachable and understandable
  with keyboard and screen reader from the places harm is likely to be
  experienced (profile, thread, feed card)?
- **Security / Skeptic:** Block must stop being honoured is already a code
  concern in dating base controller comments; is there a test and a user-
  visible guarantee that a block cannot be silently ignored after a race or
  cache?

**Evidence gap:** Real-browser keyboard and screen-reader journeys for block
and report from profile, thread, and feed; independent inspection of the new
append-only evidence; confirmation that block is enforced under true
concurrency. Consent
for commercial use is a separate path and must not be conflated with
interpersonal consent.

**Next:** End-to-end block/report journeys with a11y; Security + Ethics ballot
on enforcement and evidence durability.

## Cross-cutting semantic observations

1. **Honesty about non-E2E is a strength** in Messenger docs; it must survive
   into the product surface or it becomes a trust debt.
2. **Personality-led dating is a design-council residual (row 13)** and is
   perceptual: prompts and verification in the model layer do not prove
   optical or interactive prominence.
3. **Block is threaded through dating and feed scopes** — a real asset — but
   user-visible completeness (from every harm surface, with a11y, under race)
   is still an evidence gap.
4. **Presence and delivery state are the reliability heart of Messenger.**
   Unit contracts are necessary; failure-visible UI and multi-device journeys
   are the acceptance bar for "communicate reliably."
5. **No completion claims.** B1–B3 remain open with explicit evidence classes.

## Required follow-ups (in order)

1. Dating home/card/profile captures varying photo-vs-prompt hierarchy (B1).
2. Messenger presence/delivery failure-injection journeys (B2); the non-E2E
   disclosure check is complete at the controller-render level.
3. Real-browser block and report journeys from profile, thread, and feed,
   including screen-reader use and enforcement under concurrency (B3).
4. Full persona ballots against the captures; feed into `/fix`.
5. Promote durable findings (especially trust and consent visibility) into
   standing intents that name their evidence class.

## Status

Cluster B critique opened. Semantic pressure applied to connection and
communication surfaces. Perceptual and journey rows remain correctly gated.
Mechanical form was not the subject of this session.
