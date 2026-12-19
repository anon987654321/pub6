# pub6 wish list — batch 4

Written 2026-12-18, after the off-host receipt-lane session that landed
`ba006c25` (auth hardening, billing dead-letter, stale-assert repairs) and after
reading upstream's subsequent `/fix` pass and council sessions through
`3c41ae4f`. Every item carries an evidence class: **receipt** (an actual run in
that session), **source** (a file inspected at `3c41ae4f`), or **process**
(an event from the session itself). Carried items are marked as such; anything
the newer council logs already own is pointed at, not duplicated — reconcile
against `RAILS/COUNCIL_LOGS/rails_full_roster_e15dbef8.md` (advisory roster
critique, run r4) and `rails_fix_disposition_glm_54121ef0.md` before picking up
any item here.

Note on provenance: the sandbox behind this session was recycled afterwards and
the local clone reset, so this list was verified against a fresh clone of
`origin/main` (`3c41ae4f`). The earlier wishlist files from this workspace are
not recoverable locally; this batch is self-contained and supersedes them.

---

## Cross-tree: environment and process (the session's biggest lessons)

1. **Write down the off-host receipt-lane recipe.** The procedure that made
   this session possible was rediscovered by trial: user-space Ruby 3.4.13
   build (`./configure --prefix=… --disable-install-doc` with
   `CPPFLAGS`/`LDFLAGS` pointed at extracted headers, rpath for the extras),
   then `apt-get download` + `dpkg-deb -x` for `libyaml-dev`, `libffi-dev`,
   `libffi8`, `libvips42t64`, `libcgif0`, `libmatio13`, `libspng0`, `zsh`,
   `LD_LIBRARY_PATH` for vips, `BUNDLE_FROZEN=true` per app, `dartsass:build`
   for amber, and the fact that MASTER runs plain `ruby` with no Gemfile.
   Evidence: process — roughly an hour of the session went into this before the
   first test ran. Home: one runbook (e.g. `RAILS/test/off_host_lane.md`),
   referenced from each `bin/ci` header. The repo's own receipts already hint
   at it ("user-space Ruby 3.4.13"); the recipe deserves the same permanence.

2. **Declare test-environment dependencies per app.** The suites quietly need
   libvips (RAILS brgen boot; STUDIO postpro/repligen/selfie suites carry
   pre-existing missing-libvips failures per their own TODO), zsh
   (`test_tool_gates`), ksh (`test_maintenance_coordination`), webrick
   (`MASTER/test/test_browser.rb`), chromium (capture lanes), and a built
   stylesheet (amber's `dartsass:build` before its view tests). Only 1 of 4
   Rails apps declares a `cache_store` in `test.rb`. Evidence: receipt — five
   separate environment reds found and resolved or documented this session.
   Wish: a small `bin/env-check` per app that lists what a full receipt run
   needs, and explicit `skip` with the recorded reason where a dependency is
   known-absent (the ksh case matches the OPENBSD receipts' doctrine: a
   documented skip, not a red).

3. **Receipt freshness as a merge requirement.** Three stale marketplace
   assertions survived because no full suite ran between the typed-error
   landing and mine. Evidence: receipt — my 2,880-run brgen suite surfaced all
   three (`variant_test:46`, `order_test:58`, `order_test:237` asserting the
   retired `RuntimeError`); fixed in `9bbfb4e0`. Wish: commits that touch
   `RAILS/__shared` (the shared engine) or `MASTER/lib` carry a same-day
   full-suite receipt line in `COUNCIL_LOGS/INDEX.md` (`N runs, 0 failures at
   <sha>`), so a contract change cannot outrun its verification.

4. **Convergence guard for council sessions.** Upstream's `/fix` pass and this
   session landed identical fixes within hours (the `perception.rb` method
   split, the `test_budget` root allowlist amendment) — wasted effort plus
   conflict risk on every merge. Evidence: process — the stash/merge conflict
   and the duplicate `apply_document_checks` extraction. Wish: a session that
   begins work records "claiming X" in the relevant `COUNCIL_LOGS/INDEX.md`
   before editing, and checks `origin/main` first; the INDEX gains a claims
   column. Cheap, and it would have saved this session one collision.

5. **Own libvips once, tree-wide.** Same missing library, four victims: brgen
   boot, STUDIO postpro/repligen/selfie, and the `fiddle` build of Ruby itself.
   The user-space extraction works (libvips42t64 + three transitive debs).
   Evidence: receipt in RAILS, source in `STUDIO/TODO.md`. Wish: one pinned
   build recipe (or vendored build) under `MASTER/tools/` + the package list
   per app, replacing four ad-hoc discoveries.

---

## MASTER

1. **Refuse a constitution edit that leaves the agent cards stale.** My
   constitution fold (v1.6.13) changed `snapshot_digest`; the seven agent cards
   kept the old digest and `test_native_agent_contracts` went red one session
   later — found only because this session ran the suite. Evidence: receipt
   (red at the digest commit, green after `agent-contracts --write`). Wish:
   `master law` (or the CLI's constitution-writing paths) runs
   `agent-contracts --write` and `--check` as part of the same invocation, so
   the cards can never fall behind the digest they cite.

2. **Make the ksh receipt an explicit skip.** `test_maintenance_coordination`
   errors on hosts without ksh (`Errno::ENOENT - ksh`); no ksh package exists
   in current Debian, and the repo's own OPENBSD receipts already document
   "no ksh-family shell exists on this host" as the state of the art. Evidence:
   receipt + source. Wish: skip with the recorded reason when ksh is absent —
   the red should mean a broken tree, not a missing shell.

3. Carried from the ledger: nothing new — MASTER's cosmetic and detector debt
   was cleared by the `/fix` pass (`check MASTER` PASS 0 findings at
   `3c41ae4f`); the gates now run on push (`a3546833`), which covers most of
   what earlier batches wished for here.

---

## RAILS

**Carried, verified still open at `3c41ae4f`:**

1. One session policy owner for the cookie flags / expiry / rotation triple
   ownership (`RAILS/TODO.md` line 134). This session added server-side expiry
   to the shared concern — the triple now lives in one file, which makes the
   owner question answerable: name `Shared::Authentication` as the owner in its
   header comment and let per-app overrides fail a test.
2. Billing reconciliation command — replay Stripe subscription events against
   `BillingSubscription` rows and report drift. The dead letter
   (`Shared::BillingSyncDrop`, landed) is its raw-material source; the command
   closes the loop.
3. Retire substring-matching rescues — nearly done: exactly 3
   `message.include?/=~` sites remain in `__shared`/`brgen`/`amber` app code
   (verified by grep). Also collapse the `FEED_EVERY` alias
   (`affiliate_helper.rb:20`) into `Shared::FeedSlots` at the next feed touch.
4. `LinkEmbedRefreshJob` still takes a string model name and
   `safe_constantize`s it (`perform(model_name)`); class constant or whitelist.
5. Webhook controllers tested at the HTTP boundary; password-reset
   normalization tests.
6. **Narrowed:** integer minor units — `marketplace/fees.rb` is already
   integer cents/bps (verified); the remaining float is
   `s2s_postback_job.rb`'s `conversionprice: (amount_cents / 100.0).round(2)`,
   which is MediaGo's documented decimal-dollar wire format. The wish shrinks
   to: confirm whether MediaGo accepts an integer-micros field; if not, record
   why the float is the wire format so the ledger item can close.

**New from this session:**

7. **`remember_token` machinery has no consumer.** Every app writes
   `remember_token` / `remember_token_expires_at` (`generate_remember_token!`)
   and validates presence, but no controller or concern in any app looks a user
   up by it — it is write-only state. Evidence: source — tree-wide grep at
   `3c41ae4f` finds zero consumers outside the concern itself. Wish: retire the
   columns and machinery, or wire the persistent-login flow it was built for.
   If it is wired instead, digest the token at rest first (same leak class as
   the magic-link fix in `fd6a659d`).
8. **Declare the test cache store explicitly.** The TOTP consumption tests
   depend on a live, persistent store that Rails 8 supplies by default
   (Solid Cache) in all four test environments; none of them says so, and
   markers outlive the test database between runs. Evidence: receipt — the
   consumption reds and their fix (`Rails.cache.clear` in setup, a private
   `MemoryStore` for the replay test). Wish: each `config/environments/test.rb`
   states its store; `two_factor_test` documents the marker-persistence
   contract it relies on.
9. **Schema dumps only from the pinned pair.** A clean-DB `db:migrate` on this
   lane reordered amber's `add_foreign_key` lines (benign, but noisy) and
   stripped the `# frozen_string_literal` headers from the three solid-schema
   files — churn that has to be reverted by hand. Evidence: process. Wish:
   receipts note the Rails/sqlite pair that produced a `schema.rb`, and
   regeneration happens per release, not per incidental migrate.
10. **A local boot script for the master face.** The face's dev boot demands
    `MASTER_WEB_ORIGIN` as a canonical HTTPS origin, a 64-hex token file with
    `chmod 600`, and `XDG_STATE_HOME` outside the release — each discovered
    one 500 at a time (the error messages are excellent, but four requests to
    learn the contract is four too many). Evidence: receipt — the render
    receipt itself (49,430 bytes, 3 `:root` blocks) cost four failed boots.
    Wish: `RAILS/master/bin/dev` exporting a local-safe set of those variables.

---

## OPENBSD

1. **The weekly integrity job is broken from source.**
   `mirror/usr/local/bin/vps_weekly_integrity.sh` still sources the deleted
   `OPENBSD/lib/ci_lock.sh` and invokes the deleted
   `OPENBSD/checks/health_check.rb` (removal attributed to `f1ef8602`) —
   `OPENBSD/TODO.md` marks it open; the scheduled job cannot complete from the
   current tree. This is the highest-priority item on the whole list: a
   monitoring schedule that silently cannot run. Admit a replacement
   health-only contract or retire the schedule, after verifying what coverage
   the monitoring actually has and what is installed on the host.
2. **Nightly session-row pruning.** Server-side expiry (landed,
   `000ad524`) destroys a stale session row when its owner returns; rows for
   members who never sign in again linger forever in the `sessions` table.
   Evidence: source — my expiry design + the `sessions` schema. Wish: fold a
   `Session.where(created_at: …SESSION_MAX_AGE.ago).delete_all` into the
   existing nightly maintenance job.
3. **ksh-family receipts stay host-only.** Carry the documented gap: `ksh -n`
   receipts belong to hosts that have ksh; Linux lanes record the skip (pairs
   with the MASTER item above).

---

## STUDIO

1. **Green the suites that libvips blocks.** The tree's own TODO records that
   postpro, repligen (chain_test) and selfie (three suites plus one
   idea_picture/lora_training case) fail on missing libvips — "identical on the
   parent revision", i.e. pre-existing environment, not code. Evidence: source
   (`STUDIO/TODO.md`, current source review at `d9b741e7`). Wish: with the
   cross-tree libvips recipe in place, re-run and record full green receipts
   for those four suites; until then, record them as explicit skips.
2. **An environment matrix for the media lanes.** dilla suites are pure Ruby
   and green anywhere (86 runs/1,988 assertions recorded); postpro/repligen/
   selfie need libvips; capture/preview lanes need a browser. Evidence: source
   + this session's experience in RAILS. Wish: one line per suite in
   `STUDIO/TODO.md` naming its runtime deps, so a source review knows which
   reds are environment before trusting them.

---

## BIZ

1. **Resolve or annotate the retained adversarial findings in the propulsion
   claim register.** `BizVerify` now verifies the register structurally and
   resolves all three claim sources ("adversarial findings retained", nine
   failure variants covered in `MASTER/test/test_biz_verify.rb`) — but the
   findings themselves are still in the register, unreconciled. Evidence:
   source (`BIZ/TODO.md`, source review at `0b6f6157`). Wish: each finding
   either resolved in the copy or annotated with why it stands; the register
   is marketing claims, so an unresolved adversarial finding is a live risk.
2. **Re-run `verify.rb --compare` after pricing changes in RAILS.** The three
   plans' financial figures and the RAILS pricing path (fees, postbacks) must
   quote the same numbers; the bridge between them is untested because they
   changed on different lanes. Evidence: source — `BIZ/verify.rb` already
   records lexical overlap per pair (2,110–2,500 matched words); add the
   figures to that comparison so a fee change in RAILS trips the BIZ check.
3. **Record the PDF regeneration path in `PDF_MANIFEST.md`.** The manifest
   inventories the plan documents; nothing in the tree records how the PDFs
   rebuild when a claim or figure changes. Evidence: source — the manifest
   exists, no build path found in this session's look. Wish: one paragraph +
   the command, or an explicit "the PDFs are hand-built" statement.

---

## Reading order for whoever picks this up

OPENBSD 1 (a silently dead monitor), then the cross-tree items 1–2 (they make
every other receipt cheaper), then RAILS 2 (reconciliation closes the billing
loop this session's dead letter opened), then STUDIO 1. BIZ 1 is the only item
that changes what customers can read, which makes it slower and more delicate
than its size suggests — schedule it with the operator, not in a `/fix` pass.

---

## Corrections after the landing session (2026-12-18)

Four items turned out to be already satisfied upstream and are withdrawn; the
rest carry commit references from the landing session.

- **Withdrawn, cross-tree 3 (receipt freshness as a merge requirement):** the
  gates now run on push (`a3546833`), which covers most of the gap. The
  remaining slice — a full-suite receipt line in COUNCIL_LOGS for
  shared-engine commits — is process convention, not code.
- **Withdrawn, MASTER 1 (refuse a constitution edit that leaves the cards
  stale):** `master law` is read-only — it never edits the constitution — and
  the push gates run `test_native_agent_contracts`, so a stale-cards commit
  fails at push. The red I saw came from a session before those gates existed.
- **Withdrawn, RAILS 8 (declare the test cache store):** the shared engine's
  `config/environments/test.rb` already declares `:memory_store` for every
  app, with the reasoning in place, and the two-factor tests clear the cache
  in setup. My per-app glob missed the engine file; the wish was wrong.
- **Withdrawn, BIZ 3 (record the PDF regeneration path):** `PDF_MANIFEST.md`
  already records that every tracked PDF is a build artifact of a committed
  HTML sibling and regenerates by printing that source.
- **Landed, cross-tree 1+5:** `RAILS/test/off_host_lane.md` is the runbook
  (including the `zlib1g` runtime twin and `sass-embedded` discoveries), and
  all four `bin/ci` headers point at it.
- **Landed, MASTER 2:** the ksh receipt is an explicit documented skip
  (`8ea2ab20`).
- **Landed, RAILS carried 3–4 and 6 (narrowed), plus new 7:** FEED_EVERY
  collapsed (`8eca5fb9`), `LinkEmbedRefreshJob` whitelisted (`3c9b4b78`), the
  minor-units item closed with the MediaGo wire-format narrowing recorded in
  the ledger, and the consumer-less `remember_token` machinery and columns
  retired (`4aa717fe`).
- **Landed, RAILS new 9 and carried 2 (part):** `RAILS/master/bin/dev`
  rehearses the face with the env contract typed once (`3cd48bea`); the
  session-policy-owner item resolved by naming the owner and moving the
  expiry arithmetic to `Session::MAX_AGE`. The billing reconciliation command
  remains open.
- **Landed, OPENBSD 1 (source half) and 2:** the replacement health-only
  contract is admitted in source and wired into the weekly script
  (`684154f7`, live receipt: 11 targets, all HTTP 200); the vm23
  installed-preimage deploy remains an operator step, recorded in
  OPENBSD/TODO.md. `Shared::PruneSessionsJob` prunes rows whose owner never
  returns, nightly, with the `created_at` index in the same change
  (`194dab3e`).
- **Landed, RAILS adjacent:** the account export's failure fallback no longer
  depends on Rails being loaded (`3fcea657`) — the standalone contract test
  proved the rescue itself raised.
- **Still open as written:** cross-tree 2 (`bin/env-check` per app), cross-tree
  4 (convergence claims column), RAILS carried 5 (webhook HTTP-boundary tests)
  and the reconciliation command, and BIZ 1–2. STUDIO 1 became receipable the
  moment the lane carried libvips; see the session log for the suite numbers.
