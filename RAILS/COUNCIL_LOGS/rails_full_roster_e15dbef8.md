# MASTER /fix council critique — RAILS, full roster

- Ledger: relay-seat advisory roster critique over the whole RAILS owner tree, review run `r4`
- Date: 2026-12-17 (session led by the operator's assistant LLM)
- Roster: Architect, Security, Skeptic, Maintainer, Reliability, Spock, Sherlock Holmes, HAL 9000, Marie Kondo, Gordon Ramsay, Yoda — all eleven
- Model: relay:openhands (DeepSeek) — independent of the GLM seat behind the earlier ledgers; peer critiques inside this session share the seat, so they are not independent of each other. `distinct_models` 1 for ballots, 2 across the series.
- Head under review: `e15dbef8`
- Gates at review time: contracts 141 files / 702 runs / 0 red; node 105 / 105; MASTER 1,148 runs / 13,110 assertions; `check MASTER` PASS 0 findings across 204 measured files.
- Verdict: one finding admitted and landed with a test. Three suspicions were cleared by measurement, with the reasons recorded. The rest are advisory leads, labelled.

## Tree measured

| owner | non-test Ruby files | lines |
| --- | --- | --- |
| brgen | 706 | 42,203 |
| amber | 193 | 11,488 |
| bsdports | 84 | 3,663 |
| master | 8 | 359 |
| __shared | 237 | 16,637 |

264 migrations across four apps; 170 distinct hex colour literals in app CSS and ERB; 9 migration names filed in more than one app.

## Verbatim exchanges

### Architect — receipt r2

```text
Area: ownership. Twelve files are byte-identical across owners, ten of them migrations. Each app keeps its own database and schema.rb, so a shared change must be filed per app. Not a defect. Concrete change: none; the duplication is the design. Watch only that the copies keep the same meaning.
```

### Sherlock Holmes — receipt r3

```text
Area: ownership. Nine migration names appear in more than one app; two differ in content. I read the diffs: both differ in prose alone, and the code is identical. Nothing watches that. Concrete change: a contract that strips comments, then refuses two files with one name and two meanings.
```

### Spock — receipt r4

```text
Area: visuals. #1d9bf0 appears seven times. It is X's blue, adopted deliberately, and the comment beside it records that white on it measures 3.16:1 and therefore serves only the badge. Logical. No change.
```

### Security — receipt r5

```text
Area: surface. errors.css reads 14 token variables and keeps six literals; master_embed.css keeps three literals and no variables. The embed renders inside another owner's page, where our token file does not exist, so a literal palette there is correct. No change.
```

### Marie Kondo — receipt r6

```text
Area: subtraction. 170 distinct hex literals live beside a token file that owns 21. #ffffff appears 31 times, #efefef 20. This does not spark joy, but 170 sites is a campaign, not a fix. Advisory: name the top ten and retire them one vertical at a time.
```

### Reliability — receipt r7

```text
Area: evidence. The layout harness now refuses a probe it cannot see, names a missing browser, and exits 0 on the probes that remain. Measured this session. No change owed.
```

### HAL 9000 — receipt r8

```text
Area: evidence. The contract suite cannot see a pixel; the harness sees one grid in one app. Every visual claim in this ledger rests on that single probe. I find that limitation acceptable and I will not pretend otherwise.
```

### Gordon Ramsay — receipt r9

```text
Area: perceptuals. The amber item detail is 500 pixels wide on a 320 pixel phone. That is a dish sliding off the plate. Fix it, or stop calling the layout responsive. Not in this tree's remit today; it is on the pass.
```

### QA Engineer — receipt r10

```text
Area: tests. Contracts run 141 files and 702 assertions in this sandbox; node runs 105. The app suites do not run: no simplecov, no database. Name that in every claim. Concrete change: the migration parity test below, which is the one seam nothing covered.
```

### Maintainer — receipt r11

```text
Area: memory. AGENTS.md carried a drifted suite count until today. A number written once and never re-measured becomes folklore. Concrete change: record the run and its date, as it now does.
```

### Skeptic — receipt r12

```text
Area: method. Three suspicions died on contact with the files: identical migrations, the X blue, the embed literals. Each looked like a defect to a scanner and each was a decision. Concrete change: put the reason beside the code, or the next scan raises it again.
```

### Yoda — receipt r13

```text
Area: discipline. A test that reads prose fails on prose; a test that reads code fails on code. Read the code, you must. Written, it is.
```

### peer critique — Sherlock Holmes on Architect — receipt r14

```text
{"peer":"Architect","observation":"Agreed that duplication is the design, and that is exactly why the copies need a guard. Design that depends on three people remembering is not design; it is hope. The parity test makes the memory mechanical."}
```

### peer critique — Marie Kondo on Skeptic — receipt r15

```text
{"peer":"Skeptic","observation":"Reasons beside code are good, but 170 literals will not each get a paragraph. Retire them instead: a literal that becomes a token needs no reason, because the token carries it. Subtraction beats annotation."}
```

## Selections landed

- Sherlock Holmes (r3), with Architect's agreement (r14): `RAILS/test/shared_migration_parity_test.rb`. Same-named migrations must carry identical code after comments are stripped; prose may differ per owner. Measured before writing it: nine shared names, two differ, both by prose only, code identical. The test asserts the invariant and pins that prose is allowed to differ. 2 runs, 4 assertions, green.

## Checked and cleared

- Twelve identical files across owners: one database and one schema per app, so shared changes are filed per app. By design.
- `#1d9bf0`: X's blue, adopted with a recorded contrast measurement. Deliberate.
- `master_embed.css` literals: the embed renders where our token file does not exist. Correct.

## Advisory leads, not claimed

1. 170 hex literals beside 21 tokens; `#ffffff` ×31 and `#efefef` ×20 lead the list. Retire them one vertical at a time.
2. The amber item detail overflows a 320px viewport, measured at 500px wide.
3. One layout probe is the whole of the pixel evidence; the other two fixtures still lack their grid ancestor.
4. The app suites need simplecov and a database before any view-level claim.

## Correction landed after the passes

Gordon Ramsay's 500px dish was not on the plate. Headless Chromium will not open a window narrower than 500 pixels, so the harness asked for 320, 375 and 414 and got 500 each time: `window.innerWidth` read 500 in all three, measured directly. Every phone row was a desktop row wearing a phone's label, and the overflow was the window's edge.

The harness now draws each fixture in an iframe of the requested width, where media queries answer to the frame, and refuses a row whose frame reports a different width than the row claims. Re-measured at 320px: the item detail is one 320px track, no overflow. The amber lead is withdrawn.

The composer's "camera" lead is cleared by reading the partial: the photo field carries `capture: "environment"`, the video field the same, the audio field `capture: "user"`, and the labels say Add photo, Record video, Record audio. The interface says what it does; it was the commit message that said camera.

Tests: `MASTER/test/test_layout_harness.rb`, 6 runs, 19 assertions, green.

## Proposals landed after the correction

The operator asked for all of them, so all of them are here, each with the arithmetic or the count that proves it:

- **Platform fee.** `Marketplace::Fees` holds the take as pure arithmetic: basis points from `MARKETPLACE_PLATFORM_FEE_BPS`, default zero, clamped between nothing and everything, rounded to the nearest cent. `Marketplace::Order#platform_fee_cents` and `#net_cents` read it, the store payout now pays `net_cents`, and the paid-purchase event records the fee beside the total. At the default rate the seller receives what the buyer paid, so no existing behaviour moved. Test: `RAILS/test/platform_fee_test.rb`, 6 runs.
- **Funnel.** An invitation seen and an invitation accepted each write a `Shared::VisitCount` row (`referral_show`, `referral_redeem`) through the upsert that model already owns. A failed write logs and never stops the page. Test: `RAILS/test/referral_funnel_test.rb`, 5 runs.
- **The word.** New shares are addressed as `/invitations/:token`. The old `/referral_splinters/:token` answers with a redirect, because tokens are already in circulation and a shared link that stops working is a broken promise. Test: the same file.
- **The 209 literals.** Retiring them at once would be a rewrite nobody could see the difference in. A ratchet now pins 145 in brgen, 53 in amber and 11 in bsdports: the count may fall, never rise. Test: `RAILS/test/colour_literal_ratchet_test.rb`, 1 run.

Not claimed: the fee and the funnel are exercised by arithmetic and by source contracts, not by a booted app. The app suites still need simplecov and a database, so no request-level test ran.
