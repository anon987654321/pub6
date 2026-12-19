# Making pub6 easier for LLM sessions to work with

Written 2026-12-19, after three working sessions (auth hardening and the
`/fix`-adjacent batches, the batch-4 wishlist, and the receipt-lane landing of
2026-12-18). Every item below exists because it cost real time in one of those
sessions; each names the incident, the change, and what it costs. Nothing here
touches the repo's laws — this is ergonomics, not governance.

The honest headline first: pub6 is already unusually good for LLM work. The
receipt culture, the ledger-and-INDEX continuity, law-ID-addressable
constitution, receipts quoted inside commit messages, and enforcement tests
for conventions (engine migration paths, operator surfaces) are why a fresh
session can reconstruct state in minutes instead of hours. Most of what
follows is filling gaps around that core, not redesigning it.

## 1. Own the lane bootstrap in the repo (highest value)

The incident: the receipt lane — user-space Ruby, extracted libraries, gems —
lives off-repo, so every sandbox recycle kills it. The 2026-12-18 session
spent its first hour rebuilding it and hit two traps (the `zlib1g` runtime
twin, a migration timestamp collision) before any test ran. The runbook
(`RAILS/test/off_host_lane.md`) records the recipe as prose, but the working
scripts stayed in my sandbox and died with it.

The change: check in the two scripts the runbook describes — a lane bootstrap
(`MASTER/tools/lane/bootstrap.sh`: download, extract, configure, install,
bundle — the exact thing I ran) and a receipts runner. Session startup drops
from ~15 minutes of rediscovery to one command, and the runbook becomes
verification instead of transcription. Cost: two files, both already written
and battle-tested this session.

## 2. Extend the red ledger to the app suites

The incident: the full brgen suite at the upstream head had 6 reds that nobody
knew about — the `/fix` pass landed them without a full-suite receipt, and
nothing failed anywhere, because the push gates deliberately run only the
cheap contract suite off-host. I proved they were inherited by rebuilding the
base revision in a throwaway worktree and rerunning the failing files there.

The change: a `RAILS/test/run_apps.rb` that runs each app's full suite,
parses the receipt line, and diffs it against a per-app known-failures file —
the same mechanism `run_all.rb` already enforces for contracts, applied at
session granularity. It would have caught all six inherited reds
mechanically, without making CI slow. The throwaway-worktree-at-base check
that classified them should become a runbook recipe too ("suspect a red is
inherited?") — I improvised it and it worked first try.

## 3. Silence the SimpleCov skip noise

The incident: hundreds of `[SimpleCov]: Skipping ... which did not compile`
lines bury the minitest summary on every app-suite run. Twice I lost failure
details because a tail-captured receipt contained only that noise instead of
the failures — and the full 14-minute brgen rerun existed only to recover
what the noise had buried.

The change: route those warnings to a log file (or drop them in test env).
Two lines of coverage config, and every receipt line becomes trustworthy to
tail.

## 4. Truncate giant assertion dumps

The incident: the inherited marketplace and dating-gate failures each dump
100 KB of rendered HTML into the failure message. Identifying six reds
required reading around megabytes of response body, and my extraction tooling
kept hitting persisted-output limits — this is poison for a context window,
and a human scrolling it would fare no better.

The change: a shared test helper — say `assert_page_includes` — that on
failure prints a digest instead of the whole body (whether the needle was
present, the title, body length, head and tail slices). Failures become
readable by humans and by LLMs, and receipts stay small.

## 5. A root MAP.md router

The incident: discovery is the biggest per-session tax. Finding the
authoritative suite command meant reading the CI workflow; learning the fleet
inventory's YAML shape meant reading `apps.yml` end to end; learning that the
engine has no migrate path meant finding one comment deep in `engine.rb`
(the best trap-warning in the repo — but you have to know it exists).

The change: one page at the root that routes: which tree owns what, where
receipts and session ledgers go, where the fleet inventory and the lane
runbook live, which suite runs which layer and what receipt line to expect.
Keep it to one screen. Enforce it in-culture: a contract test asserting every
path the map names exists, so it cannot drift into the same lie the tree
already refuses to tell elsewhere.

## 6. A migration timestamp convention

The incident: my `20261218120000` migration collided with an upstream
migration from the same day. The failure mode was the worst kind — `db:migrate`
exited 0 and silently did nothing until I queried the column directly.

The change: one line of convention next to the engine's no-migrate-path
comment: timestamps are date plus the UTC HH:MM of writing, and check
`ls db/migrate | tail` first. Collisions become near-impossible instead of
per-diurnal certainties, and the convention test that already guards the
directory is the natural place to enforce uniqueness.

## 7. Mark which tests need which context

The incident: shared-engine tests and the STUDIO suites run as plain minitest
(no Rails, no database — fast and ideal for LLM loops), while app suites need
`db:test:prepare` and a bundle context. I established this by trial and error,
one probe run at a time.

The change: one line per test directory (helper comment or runbook table)
naming its context: standalone / engine / app / contract. Cheap to write,
saves a probe cycle every session.

## 8. What I would not change

The anti-change matters as much as the changes. Do not add CI that runs the
app suites on push — the repo deliberately keeps CI off-host and cheap, and a
20-minute gate invites "green by timeout". The red-ledger runner in item 2
buys the same safety at session granularity for free. Do not convert the
constitution into something shorter — its length is addressable by law ID,
which is more LLM-navigable than a summary. Do not merge the five trees'
documentation into one doc — the router in item 5 solves discovery without
creating a second copy to maintain (the tree already refuses second copies
by law).

## If this gets landed

Items 1, 3, 6 and 7 are small and mechanical — one commit each, receipts
trivial. Items 2, 4 and 5 are one-commit boundaries with real (if modest)
tests. All are batch-5-shaped: no tree's laws move, every change pays for
itself the next time a session starts cold.
