# Receipt-lane landing session — GLM, 2026-12-18

Session over `3c41ae4f` (off-host, user-space Ruby 3.4.13, lane recipe now
recorded in `RAILS/test/off_host_lane.md`). Ten landed boundaries, one
inherited-red census with base-revision evidence, one withdrawn-wishlist note.
Every claim below carries its own receipt line; nothing was landed without
one.

## Landed boundaries (oldest first)

| commit | boundary |
| --- | --- |
| `8ea2ab20` | MASTER: ksh receipt becomes a documented skip on hosts without ksh |
| `3c9b4b78` | RAILS: link-embed refresh sweep whitelists its model name |
| `8eca5fb9` | RAILS: FEED_EVERY alias collapsed into Shared::FeedSlots::CADENCE |
| `3fcea657` | RAILS: account-export fallback stops depending on Rails being loaded |
| `4aa717fe` | RAILS: consumer-less remember_token machinery and columns retired |
| `194dab3e` | RAILS: Shared::PruneSessionsJob + Session::MAX_AGE + created_at index + schedules |
| `3cd48bea` | RAILS: master bin/dev rehearses the face with its env contract typed once |
| `684154f7` | OPENBSD: replacement health-only weekly contract admitted |
| `c2831358` | docs: off-host lane runbook, ci pointers, STUDIO environment matrix, ledger closures |
| `4359c0f6` | OPENBSD/MASTER: health check relocated to MASTER per the operator-surface contract |
| `0ce82153` | RAILS: session-boundary test reads Session::MAX_AGE (this session's own regression, caught by the full-suite receipt) |

## Suite receipts (this checkout, this session)

- MASTER `rake test`: 1,206 runs, 14,794 assertions, 0 failures, 0 errors,
  1 skip (the documented ksh skip). One earlier run showed 1 error that did
  not reproduce on rerun; treated as an environment flake, noted here rather
  than hidden.
- Contract suite `RAILS/test/run_all.rb`: 145 files, 722 runs, 0 red.
- brgen: 2,885 runs, 15,072 assertions — 4 failures, 1 error before `0ce82153`
  (the error was this session's stale-constant regression; the 4 failures are
  the inherited reds below). After the fix the boundary file reads 13 runs,
  58 assertions, 0 failures; the remaining reds are inherited, see below.
- amber: 647 runs, 3,338 assertions, 0 failures, 0 errors, 3 skips.
- bsdports: 291 runs, 959 assertions, 2 failures — both inherited, below.
- master (app): 7 runs, 57 assertions, 0 failures.
- STUDIO with the lane's libvips: dilla 199 runs / 0 failures (11 files),
  repligen 154 / 0 (11 files), selfie 325 / 0 (25 files, including the
  `--approve-spend-usd` guard working as designed), postpro 99 runs with
  1 failure that did not reproduce on rerun (flaky, not ledgered).
- Replacement health check live: 11 public targets, all HTTP 200 on first
  run; a later sandbox egress flap to the bsdports domains produced a named
  `EOFError` and exit 1 — the measurement contract working as intended.

## Inherited reds, with base evidence

Six app-suite reds fail identically at `3c41ae4f` before this session's
commits (verified in a throwaway worktree at that revision). They landed with
the Claude `/fix` pass without a full app-suite receipt — the same
stale-receipt pattern the batch-4 wishlist warned about. Recorded, not fixed
by guessing upstream intent; each needs the owning session to decide code vs
expectation.

| suite | test | expectation vs actual |
| --- | --- | --- |
| brgen `dating_identity_gate_test` | an unknown bypass value opens nothing; without Vipps configured the profile form stays locked | expects redirect to `dating.brgen.no/session/new`; the gate redirects to `dating.brgen.no/` (after `a57e0e2e` "name only a configured verifier") |
| brgen `marketplace_variants_test` | the listing page offers the versions in stock | expects `order[variant_id]` and `M —` in the page; the buy bar renders no variant select when the listing is in stock (the stock-0 case at line 139 passes) |
| brgen engines/marketplace `listing_and_store_outline_test` | the seller's dashboard and offers are headings with translated statuses | heading/status mismatch in the rendered seller dashboard |
| bsdports `passwordless_sessions_test` | a valid link signs in and burns the token; requesting a link mails an absolute URL that resolves | both fail at base; magic-link machinery untouched by this session |

## Environment notes

- The full-suite receipts cost ~14 min for brgen and ~7 for amber on this
  host; the lane rebuild cost one failed Ruby build (zlib runtime twin) and
  one timestamp collision with an upstream migration, both now runbook lines.
- The schema-dump churn predicted in the wishlist batch-4 (stripped
  `# frozen_string_literal` headers on the three solid-schema files) showed
  up exactly as expected during the migration runs and was reverted rather
  than landed.
