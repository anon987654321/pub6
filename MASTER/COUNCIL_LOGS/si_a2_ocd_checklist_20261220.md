# SI-A2 — OCD capture / candidate / ballot checklist

2026-12-20. Zero optional steps. Standing intent:
`standing_intents_design_council_captures_20261220.md` (SI-A2).
Design-council row 1. Product intent: "Discover and participate in local life."

A step is done only when its evidence artifact exists and is linked from the
session log. "Looks fine" is not a step.

---

## 0. Preconditions (blockers — do not start captures until all true)

| # | Check | Evidence |
|---|--------|----------|
| 0.1 | `master check MASTER` PASS | log line / exit 0 |
| 0.2 | Browser engine ≠ obscura; `@browser` available | tool env receipt |
| 0.3 | `independent_reviewers?` true (≥2 distinct configured reviewers) | config + probe |
| 0.4 | Target pages are admitted static HTML surfaces **or** a documented Rails capture path that feeds the same compare API | path list |
| 0.5 | Two city apexes chosen (recommend `brgen.no` + one other live apex) | named pair |
| 0.6 | Unauthenticated session (no login cookies) for control captures | cookie jar empty |
| 0.7 | Standing intent SI-A2 cited in the session log header | log header |

If any row fails → stop. Do not partial-run candidates.

---

## 1. Control captures (current front page)

| # | Action | Artifact | Fail if |
|---|--------|----------|---------|
| 1.1 | Capture unauthenticated `https://{apex}/` viewport (above the fold) for city A | `controls/A_fold.png` + URL + timestamp | blank, error page, logged-in chrome |
| 1.2 | Full-page scroll capture city A (or multi-fold set) | `controls/A_full.png` (or set) | missing primary modules |
| 1.3 | Repeat 1.1–1.2 for city B | `controls/B_fold.png`, `controls/B_full.png` | city B shows city A content |
| 1.4 | Record Host, city tenant, feed mode (Following vs fallback), cold-start flag | `controls/meta.json` | tenant or feed mode unknown |
| 1.5 | Note first optical stops in writing (3 bullets max per city) **before** seeing candidates | `controls/first_look_notes.md` | notes written after candidates |

Fingerprints of control screenshots must be stable across two consecutive
captures of the same URL (same session conditions). If not, fix flake before
candidates.

---

## 2. Candidate set (3–5 + control)

Constitution / `VisualCandidates::CANDIDATE_RANGE` = 3..50. For SI-A2 use
**exactly 4 candidates + control** unless a written reason forces 3 or 5.

| ID | Intentional difference (one primary axis each) | Forbidden |
|----|-----------------------------------------------|-----------|
| control | Current production | — |
| C1 | Local-life signal optically primary (city, nearby, participate) | pure colour tweak |
| C2 | Single primary CTA (join / participate) dominates fold | same hierarchy as control |
| C3 | Listen / playlist unit elevated as co-primary | decorative only |
| C4 | Vertical grid demoted; content density over chrome | new brand, new copy inventing features |

| # | Action | Artifact | Fail if |
|---|--------|----------|---------|
| 2.1 | Implement each candidate as scoped file set (no checkout write until after ballot) | candidate file maps | edits outside admitted scope |
| 2.2 | Render each candidate under same URL/session conditions as control | `candidates/C{n}_fold.png` | fingerprint equals control or another C |
| 2.3 | Assert all screenshot fingerprints unique | `candidates/fingerprints.json` | any collision |
| 2.4 | Record source fingerprint before/after compare | ledger receipt | source changed mid-compare |

`compare_candidates` raises if screenshots do not differ — that failure is a
**hard stop**, not a soft warning.

---

## 3. Reviewer ballots (independent, reciprocal)

| # | Action | Artifact | Fail if |
|---|--------|----------|---------|
| 3.1 | Seat ≥2 independent reviewers (not the same model twice) | reviewer id list | one reviewer only |
| 3.2 | Blind presentation: no labels “current” vs “new” in the prompt | prompt text in log | labels leak preference |
| 3.3 | Each reviewer votes per candidate vs control with reason | raw ballot JSON | missing reason |
| 3.4 | Reciprocal / peer critique pass if machinery requires it | peer critique log | skipped without written waiver |
| 3.5 | Publish full chat log per seat (model, system, user, raw reply) | `ballots/{seat}.md` | summary-only |
| 3.6 | Skeptic seat must run and may veto unanimous praise without evidence | Skeptic ballot | Skeptic skipped |

Unanimous “ship C2” without Skeptic = **invalid session**.

---

## 4. Selection and non-selection

| # | Action | Artifact | Fail if |
|---|--------|----------|---------|
| 4.1 | Shortlist from ballots only | `shortlist.json` | shortlist from operator taste |
| 4.2 | Editor pass on shortlist + control only | editor receipt | editor sees rejected candidates |
| 4.3 | Outcome is one of: `selected=C{n}` \| `selected=null` (keep control) | outcome line | “tweak later” |
| 4.4 | If selected ≠ null: `apply_visual_candidate` then **final verification** still required | apply receipt status INCONCLUSIVE until verified | treated as done on apply |
| 4.5 | If selected = null: write why no candidate beat control | `no_change_reason.md` | silent drop |

---

## 5. Product-intent checklist (must answer in the log)

Answer each with evidence reference (capture id or ballot quote):

1. Can a new visitor answer “what can I do here?” from the fold without scrolling?
2. Is “local life” legible within ~5 seconds (city scope, not generic social)?
3. Is the primary optical stop aligned with discover + participate (not chrome)?
4. Does Following cold-start / fallback labelling remain honest and visible?
5. Does any candidate bury participate behind marketing modules?

Any unanswered item → session incomplete.

---

## 6. Accessibility minimum (same captures)

| # | Check | Fail if |
|---|--------|---------|
| 6.1 | Primary CTA reachable by keyboard in candidate HTML | tab order skips CTA |
| 6.2 | Landmarks / headings describe the job | only generic “Home” |
| 6.3 | No information solely by colour in the primary signal | colour-only hierarchy |

Full a11y audit can follow; these three are mandatory for SI-A2 close.

---

## 7. Close criteria

SI-A2 may move to **PROVISIONAL** only when:

- Sections 0–6 complete with artifacts  
- Outcome recorded (selected or explicit no-change)  
- Council log published and indexed  
- If selected: apply receipt + final source verification plan dated  

SI-A2 may move to **CLOSED** only when:

- Provisional met, and  
- Production verification (or staged host) confirms the same optical hierarchy under live Host/tenant, and  
- No regression on cold-start fallback labelling  

Anything less stays **OPEN**.

---

## Status

Checklist only. No captures run in this log. Next action: satisfy section 0,
then 1.1.
