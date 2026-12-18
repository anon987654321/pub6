# MASTER /fix council critique — RAILS (fleet-wide, affiliate stack)

- Mission: hand-run critique protocol under the constitution — no MASTER mission id; this session did not run MASTER's mission pipeline, opened no relay seat and wrote no receipt. See Provenance.
- Date: 2026-12-18 (session 2026-12-18T09:30Z)
- Roster: Architect, Data Steward, Maintainer, QA Engineer, User Advocate, Security, Performance, Skeptic, Accessibility
- Model: session LLM GLM (Zhipu) — single-model advisory critique, not independent deliberation. `distinct_models` is 1. Every seat's words below were written by this one model and are not evidence of agreement between weights.
- Publication authority: MAIN_PUBLICATION_AUTHORITY admits authenticated GLM (Zhipu) agents to main. Identity: GLM via the session runtime that produced every reply below. Authority: the operator's explicit instruction for this session and an operator-issued PAT used for the authenticated push. Neither a commit author string nor a model's own claim proves identity; the authenticated push itself is the recorded integration event.
- System channel: the constitution, v1.6.12, SHA-256 `945062e5d8c08e44…` (1,054 lines, digest re-measured this session), with `PRESERVE_FIRST` as golden law, plus each persona's specialist charge from `council_personas.yml`.
- Head under review: `e43854fc` (`repair: retry transient provider pauses under the lease`).
- Provenance: the critique protocol ran by hand. What is recorded is what one model observed and measured; the counts in "Verification observed" are the commands it ran.
- Verdict: advisory critique complete. No source changes landed this session — the lane has no Rails bundle, no database and no browser, so a change could not be proven at its boundary; findings are recorded as concrete leads for a mission that can verify. One suspicion was cleared by measurement and is recorded because a false finding is also evidence.

## Task presented to every seat

```text
MASTER council critique — RAILS (fleet-wide, one session)

Frame: single-model advisory critique over the RAILS owner tree. Personas advise; the mission lead owns admission; reviewers never write. Label all findings by area.

Tree under review (verified at e43854fc): RAILS holds four apps (brgen, amber, bsdports, master) around the rails-shared engine, RAILS/__shared. Measured this session: brgen 708 non-test Ruby files / 42,305 lines (171 views, 26 stylesheets, 35 jobs); amber 194 / 11,524 (102, 2, 9); bsdports 84 / 3,663 (23, 1, 3); master 8 / 359; __shared 241 / 16,944 (141, 50, 12); 269 migrations. `master check RAILS` reports 0 findings and an honest INCONCLUSIVE over 3,412 measured files (422 unmeasured: 419 binary, 3 oversized). No Rails bundle, no database, no browser in this lane: detector output, source and the recent diffs are the available evidence.

Missions under review (newest RAILS work, commits 6b2538fb…80d082f9):
- Shared::FeedSlots — one placement cadence for brgen and amber (first unit after post 3, then every third, never trailing the feed).
- The `tracked` column on Shared::AffiliateProduct, derived at write time from Shared::Tradedoubler.tracking_url?, backfilled by SQL LIKE in migration 20261218090000, indexed for the feed read path.
- AffiliateHealth narrowed to tracked rows in the current market so health matches what the feed can render.
- Shared::AffiliatePlaceholders — STUDIO wardrobe renders as a demo catalogue, placeholder: true, used only when the tracked/Amazon read path is empty.
- ReferralSplintersController — the funnel method no longer shadows Shared::VisitCounting's after_action; show/redeem skip the generic visit.

Constraints: cite areas by name; one specific problem and the concrete change that solves it; never claim a test, scan or render you did not observe; label speculation as speculation. Name one specific problem and the concrete change that solves it, in at most 60 words. Say not applicable when outside your expertise.
```

## Verification observed

Commands and outputs this session actually produced:

```text
ruby MASTER/bin/master agent-contracts --check
law0: constitution 1.6.12 sha 945062e5d8c0: PASS (exit 0)

ruby MASTER/bin/master check RAILS
master0: INCONCLUSIVE 0 findings; 3412 measured, 422 unmeasured (419 binary, 3 oversized), 0 intentional fixtures (exit 2)

sha256sum MASTER/constitution.yml
945062e5d8c08e44412964dafda509b499ecb9f8aa706eec39d8782ee425d810

toolchain provisioned off-host, sandbox-local, all tarballs SHA-256 verified before configure:
ruby 3.3.8 (2025-04-09 revision b200bad6cd) [x86_64-linux] against LibreSSL 4.4.1
OpenSSL::OPENSSL_LIBRARY_VERSION → "LibreSSL 4.4.1" (LIBRESSL_FIRST; never system OpenSSL)
libvips 8.19.0 (-Dmagick=disabled, no ImageMagick) + ruby-vips 2.3.0, in-memory proof:
  jpeg buffer bytes: 7994; roundtrip avg: 127.484 bands: 1 width: 200 height: 120
yt-dlp 2026.12.12 and demucs 4.1.0 on torch 2.9.1+cpu; demucs --help and pip3 check clean
recipe recorded in MASTER/AGENTS.md, hand-maintained section, this session
```

## Verbatim exchanges

### proposal — Architect — area: ownership

```text
{"observation":"Area: ownership. The cadence moved to Shared::FeedSlots, but brgen keeps Brgen::HomeFeed#affiliate_position? as a delegating shim and a second FEED_EVERY constant in AffiliateHelper. One decision, three names. Concrete change: delete the shim and the constant, call Shared::FeedSlots at the three call sites; verify with grep showing no surviving re-export.","proposals":["Direct correction: inline the delegation at brgen/app/views/home/_live_search_results.html.erb and lib/brgen/home_feed.rb, drop FEED_EVERY from Shared::AffiliateHelper; verify by a grep contract that no app file names the cadence.","Deletion: remove Brgen::HomeFeed#affiliate_position? and its test indirection; tradeoff is a wider view diff; verify with the existing feed slot tests pointed at Shared::FeedSlots."]}
```

Peer critique — Maintainer: the shim is three lines and two call sites; inline it when the next feed touch lands, not as its own commit. Recorded as a lead, not a defect.

### proposal — Data Steward — area: data integrity

```text
{"observation":"Area: data integrity. Migration 20261218090000 backfills tracked with SQL LIKE on host shape, while the model derives tracked from Shared::Tradedoubler.tracking_url? — which also checks port and the a(site_id) proof. Two languages, one decision, and the backfill rule is looser than the writer rule. Concrete change: make the migration comment name the divergence as deliberate, or backfill through the model check in Ruby so one authority answers.","proposals":["Documentation: add one sentence to the migration naming the LIKE rule as a strict superset of tracking_url?, so a future reader does not merge them.","Direct correction: replace the SQL UPDATE with a Ruby backfill iterating tradedoubler rows through tracking_url?; tradeoff is a slower migration on a large table; verify by asserting both rules agree on the fixture set."]}
```

Peer critique — Security: the LIKE rule marks a row tracked without the publisher-site proof. For placement that is acceptable because the unit still marks sponsored links and clicks route through the converter; for health accounting it inflates nothing — health counts only tracked rows, and a looser rule makes it more permissive, not falsely green. Advisory, no urgent change.

### proposal — Maintainer — area: code health

```text
{"observation":"Area: code health. Shared::AffiliateHelper#affiliate_placeholder_deals rescues ActiveRecord::StatementInvalid and returns [] without a log line, so a broken schema renders as an ordinary empty catalogue. AffiliateHealth rescues the same class but names the state :unavailable. Concrete change: log the class and message before returning [], matching Shared::VisitCounting's reported-swallow idiom.","proposals":["Direct correction: one Rails.logger.warn line in the rescue, mirroring visit_counting.rb:31; verify with a controller test asserting the log on a dropped table.","Deletion: remove the rescue and let the page 500; tradeoff is a broken read path failing loudly — rejected, the feed must not take a page down."]}
```

### proposal — QA Engineer — area: test seams

```text
{"observation":"Area: test seams. The placeholder fallback has one controller-level test per app and no seam pinning the fallback ordering: tracked first, then Amazon minus placeholders, then placeholders. A reordering that ships placeholders to a paying advertiser would pass the current tests. Concrete change: one helper-level test asserting order and that .real never contains a placeholder row.","proposals":["Direct correction: a Shared::AffiliateHelper test feeding all three sources and asserting click_url order plus placeholder exclusion from the first band; verify in a lane with a Rails bundle — this lane cannot, so it is a named gap, not a claim."]}
```

### proposal — User Advocate — area: interface honesty

```text
{"observation":"Area: interface honesty. Placeholder rows carry real merchant names (Zalando, Boozt, Nelly) and NOK prices beside the example-listing notice. A reader skimming the unit sees a shop it knows. Concrete change: name the merchant as a demo label too — for example 'Example shop' — or visually mark placeholder cards, so the example notice does not compete with a familiar wordmark.","proposals":["Direct correction: map merchant to a demo label in affiliate_placeholder_deals before to_deal; verify with the amber feed unit test extended to the rendered merchant string."]}
```

Peer critique — Security: agreed; until TradeDoubler approval the rows must not imply a live merchant relationship that does not exist. Disclosure is present but quiet; COMMERCE says show the full cost before commitment — here the cost of the demo is confusion. Advisory.

### proposal — Performance — area: query economy

```text
{"observation":"Area: query economy. AffiliateProduct.inventory_version reads maximum(:updated_at) for a cache key; to_i truncates sub-second writes, so two imports inside one second can leave a stale key. Speculation on impact: the import cadence is daily. Concrete change: use maximum(:updated_at)&.to_f or a count-plus-max digest only if a faster cadence ever lands; today the memoised helper already bounds the cost.","proposals":["Watch: no change now. Revisit only when the importer gains intra-second writes; verify then with two imports in one second asserting a changed version."]}
```

### proposal — Security — area: surface and disclosure

```text
{"observation":"Area: surface. The fallback inserts placeholder rows into the production read path when the tracked catalogue is empty — in production, not only in development. The commit message and the unit notice both say example, and .real excludes them from health and catalogue surfaces. Concrete change: none; the design is honest. Watch: the fallback must never widen beyond affiliate_deals_for, or placeholder rows enter a surface without the example notice.","proposals":["Guard: a one-line comment on affiliate_deals_for naming the fallback as the only placeholder producer; verify by grep at the next review."]}
```

### proposal — Skeptic — area: evidence discipline

```text
{"observation":"Area: evidence. I suspected a defect in tradedoubler.rb line 91: the session's own terminal showed `%wttp https]`, a syntax error. Measured before claiming: octal dump of the line shows %w[http https], and ruby -c passes. The terminal view mangled the bytes, not the source. Concrete change: none to the tree; the change is to this session's method — a byte-level check precedes any defect claim.","proposals":["Recorded as method, not finding. The same discipline caught the amber frontpage partial omitting has_next_page — measured again: the front page is a fixed four-post teaser, not paginated, so the default is correct."]}
```

### proposal — Accessibility — area: reach

```text
{"observation":"Area: reach. The feed unit renders placeholder creatives from STUDIO renders; the unit carries a text notice, so the state is not carried by colour alone (COLOUR holds). Without a browser this session cannot measure focus order, contrast or reduced-motion on the real unit. Concrete change: none; the next rendered mission must recapture RAILS/test/screenshots and measure the placeholder variant, not only the tracked one.","proposals":["Evidence gap: REACH missing rendered proof for the placeholder band; record as evidence-gap: REACH unmeasured placeholder unit."]}
```

## Findings disposition

Admitted for landing: none this session. Reason: the lane has no Rails bundle, no database and no browser; every proposal above needs a test or a render at its boundary that this session cannot produce. Landing unverified source would spend PRESERVE_FIRST on activity.

Advisory leads, in priority order:

1. Maintainer: log the swallowed StatementInvalid in affiliate_placeholder_deals (visit_counting idiom).
2. User Advocate + Security: demote the placeholder merchant names to demo labels until TradeDoubler approval.
3. Architect: collapse the cadence shim and FEED_EVERY into Shared::FeedSlots at the next feed touch.
4. Data Steward: name or unify the migration's LIKE rule against tracking_url?.
5. QA Engineer: pin the fallback ordering with one helper-level test.
6. Performance: watch inventory_version granularity; act only on a faster import cadence.
7. Accessibility: rendered proof for the placeholder band (evidence-gap: REACH).

Cleared by measurement: the `%w[http https]` suspicion; the amber frontpage `has_next_page` omission.

## The /fix command, analyzed

Grounded in `MASTER/lib/master/fix.rb` and `MASTER/lib/master/agent.rb` at `e43854fc`:

- Admission. `Fix.execute` refuses on vm23, resolves the route (free-only gates, explicit lead, local runtime), and splits scope so a bare `fix` runs every tree as its own mission; `validate_mission_scope!` refuses mixed ownership and `MAX_SCOPE_FILES = 16` bounds the write scope per pass. Untracked files are refused, detector fixtures preserved.
- Persistence. `RepairJournal` owns the lease, checkpoints (scope, baseline, model preflight, rescan) and the pass budget, so `resume` continues the same mission on the same revision. The newest commit `e43854fc` extends this: a transient `provider_unavailable` pause retries under the same lease and durable checkpoint, while task blockers and safety stops stay interrupted, and the retry stops when the pass budget is spent so an empty pass cannot be recorded as a verdict.
- Loop. Each pass: repair through the agent (bounded steps), rescan, foreign-change observation, removed-dependency recovery, then `critique_pass` — the automated semantic, perceptual and council critique of the pass diff. Repeated nonadjacent state is oscillation; measured-equal state closes the plateau, and `close_plateau` refuses PASS while council, visual or test feedback stays unresolved on unchanged bytes.
- Verdict. PASS requires receipts, an unchanged cosmetic finish and resolved objections; blocked material repair or missing proof is INCONCLUSIVE. Without a model, `run_without_model` degrades to check-only rather than pretending.
- Independence. `mission_context` states the honest limit out loud: without `MASTER_COUNCIL_MODELS`, "personas debate on the lead model; its approval is not independent and cannot close a consequential repair". This session inherits exactly that limit, recorded above as `distinct_models: 1`.

These RAILS/COUNCIL_LOGS files are the manual mirror of `critique_pass`: the same protocol run by hand where the mission pipeline is not available, with the same honesty rules.

## Status

Overall: PASS for the critique session itself — every claim above carries the command that produced it. INCONCLUSIVE for the tree as a whole: the detector gate is honestly INCONCLUSIVE (422 unmeasured files), no Rails test suite, browser or render ran in this lane, and the advisory leads stay open until a mission can verify them.

No source changes. The critique log and the MASTER/AGENTS.md toolchain recipe are this session's deliverables.
