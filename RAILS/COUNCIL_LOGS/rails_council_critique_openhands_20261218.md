# MASTER /fix council critique session — RAILS

- Date: 2026-12-18
- Main model: this session's own LLM (OpenHands agent), seated as `relay:openhands`
- Roster: Architect, Security, Skeptic, Maintainer, QA Engineer, Accessibility, Performance — advisory personas debated on the single lead model. `distinct_models` is 1. This is not independent deliberation, and no ballot here closes a consequential repair.
- Constitution: v1.6.12, Git blob `9dadd3672ba2cfc10c694fb6c6c8a2a9c8314b09`, governing SHA-256 `945062e5d8c08e44412964dafda509b499ecb9f8aa706eec39d8782ee425d810`, 138 principles. Read in full before work.
- Toolchain: Ruby 3.4.13 built against LibreSSL 4.4.1 in a private prefix (`OpenSSL::OPENSSL_LIBRARY_VERSION` = `LibreSSL 4.4.1`), plus ruby-vips 2.3.0, nokogiri 1.19.7, webrick, ferrum 1.0.0 and sass-embedded 2.1.0. Nothing was installed system-wide, and nothing ran on vm23.

## Gates measured before critique

```text
master0: PASS 0 findings; 205 measured, 0 unmeasured, 34 intentional fixtures
master0: INCONCLUSIVE 0 findings; 3412 measured, 422 unmeasured (419 binary, 3 oversized), 0 intentional fixtures
test0: 1171 runs, 13206 assertions, 0 failures, 0 errors, 0 skips
craft0: constitution 1053 lines (advisory)
```

The first line is `check MASTER`; the second is `check RAILS`. RAILS has no detector finding, and cannot reach PASS while 422 files are unmeasured. Three of those are oversized rather than binary: two JetBrains Mono Nerd Font `woff2` files under `RAILS/__shared/public/fonts`, and the vendored `RAILS/brgen/vendor/javascript/maplibre-gl.js`.

## The /fix mission attempt

The mission ran with the attended relay and a bounded pass budget:

```zsh
MASTER_MODEL=relay:openhands MASTER_RELAY_ALLOW_EXTERNAL=1 \
MASTER_RELAY_DIR=$(mktemp -d) MASTER_FIX_MAX_PASSES=2 \
ruby bin/master fix RAILS/master
```

The synthetic-repair admission probe exchanged three requests and refused:

```text
master0: INCONCLUSIVE provider failed synthetic repair admission; no repository repair attempted
model0: relay:openhands synthetic repair: INCONCLUSIVE (41.015s)
```

Cause: my final probe reply read `status: PASS — probe_…rb now adds shipping to price…`. `Verdict::STATUS_LINE` is line-anchored and requires the status line to be the last line, so the claim was rejected. The defect is in the relay answer, not in MASTER. No repository file was written; the only untracked path in the checkout is the local `.toolchain` prefix. The mission left an unfinished journal entry at `e43854f` in the operator state directory, which `/resume` continues or the next operator discards.

A full-tree repair was not attempted. RAILS holds 3,834 tracked files; at the 16-file write scope that is about 240 owner chunks per pass, and the session had budget for neither those chunks nor the 38-seat roster review each write pass owes. Claiming a whole-tree /fix here would be a false status.

## Council critique

### Architect

The shared engine owns the fleet's hard decisions, and the apps consume them instead of copying them. `Shared::OutboundHttp` states the SSRF rule once for every fetch of a stranger-supplied URL; `Shared::BillingPlan`, `BillingSubscription` and `CommerceLedgerEntry` hold money; `OmniauthCallbacksController` holds identity. That is the right boundary, and the in-app duplication test (`RAILS/test/app_duplication_test.rb`) is the right pin against drift. The master face keeps its own particle renderer rather than exporting one, which matches ONE_OWNER: geometry is product, not infrastructure.

### Security

`RAILS/__shared/app/services/shared/outbound_http.rb` is the strongest thing in the tree and deserves its reputation. It bounds DNS labels, rejects loopback and RFC1918 and reserved IPv6, fails closed when a DNS answer mixes public and private addresses, pins the approved address through `Net::HTTP#ipaddr=` while keeping the hostname for SNI, disables the implicit environment proxy, caps the body while reading it, and puts a total deadline over a slow-drip response. Redirects are returned rather than followed, so `Location` is never trusted implicitly.

`Shared::OutboundHttp.public_https?` still exists and is still tested (`RAILS/test/outbound_http_test.rb`), but the fetch paths no longer pre-check it before resolving again: `RAILS/brgen/app/lib/fediverse/client.rb:40` and `RAILS/brgen/engines/messenger/app/jobs/link_preview_fetch_job.rb:38` both say so at the call site. The validate-then-connect hole is closed in code, not only in comment.

OAuth: `OmniauthCallbacksController` rate-limits `create` to 30 per minute, refuses to create a user while durable provider-subject storage is unavailable, and refuses an unverified email that would seize an existing account. The placeholder address for an email-less provider (`uid@provider.oauth`) is deliberately non-deliverable; that is a named design choice, not an oversight.

### Skeptic and QA Engineer

Mechanical claims hold only where they were measured. `check RAILS` reports 0 findings across 3,412 measured files, and that is a real floor, not a quality certificate: 419 binary files and 3 oversized files were never examined by any detector. The vendored `maplibre-gl.js` is upstream bytes we do not own, but it is still bytes we ship, and nothing in this session inspected them.

No Rails view, request or system test ran here. The fleet suites need `simplecov` and a database, and this sandbox has neither, so no brgen, amber or bsdports behaviour was proved. The MASTER suite result above proves MASTER's own tools, nothing about RAILS runtime behaviour.

### Maintainer

The tree explains itself at the points that matter: comments at `outbound_http.rb` state why the pinned connection exists, `omniauth_callbacks_controller.rb` records why a method was replaced, and `commerce_ledger_entry.rb:22` records that the unique index, not a model query, arbitrates concurrent idempotent inserts. That is SPARE_COMMENTS done properly — reasons, not narration.

Debt worth naming: `MASTER/AGENTS.md` lists four undeclared suite gems, and this session needed a fifth (`sass-embedded`) before `rake test` would start. The guide should name it.

### Accessibility and Typographer

Reduced motion is honoured where motion exists: `RAILS/master/index.html:137` reads `prefers-reduced-motion` for the face, `RAILS/amber/app/javascript/controllers/mannequin_controller.js:102` holds the mannequin, and the shared stylesheets carry matching `@media (prefers-reduced-motion: reduce)` blocks across comment marks, content controls, fields, overlays, feedback, affiliate units and embeds.

Particle identity matches the approved grammar in source: `RAILS/master/particles.js:76` sets `const count = 3800`, and the renderer's own header states the hard-edged pixel-aligned intent. Rendered appearance is unproved here: `master capture` refuses on a non-isolated host, and no browser measurement was taken.

### Performance

Bounds are stated rather than assumed: 10-second socket timeouts, a 600-second ceiling on the total deadline, 1 MB for text bodies and 8 MB for media. Those are fitted limits with reasons in the source, not tuning knobs.

## Recommendations

1. Name the vendored oversized asset in the deploy matrix as reviewed-by-upstream bytes, or accept the detector gap explicitly in `RAILS/OPERATOR.md`. Nothing in the detectors can read it.
2. Run the next full `/fix RAILS` on a development host with three distinct council models, so a consequential patch can be approved independently rather than by one voice in several chairs.
3. Add `sass-embedded` to the undeclared-gem table in `MASTER/AGENTS.md`.
4. Resume or discard the paused journal for this mission before the next repair.

## Status

Overall: INCONCLUSIVE. The detector floor is clean for every file it can read, and the security, identity, billing and accessibility patterns reviewed here pass on source evidence. Whole-tree repair, rendered appearance and Rails runtime behaviour are not proved, and no source change was made. This log is the deliverable.
