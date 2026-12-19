# /fix ledger

One subject: what a `/fix` pass measured, what it repaired, and what it refused
to touch. Append one section per pass; do not open a file per commit.

## History audit, 2026-12-18

Method: `git fetch --unshallow` (2,600 commits, 2026-12-04 to 2026-12-18), then
one streaming pass over `git log --all -p` — 1,428,890 added lines matched
against GitHub, AWS, Slack, OpenAI and private-key shapes.

No credential exists in any commit. Both matches are fixtures: a synthetic
token of the `ghp_` shape in the redaction test at `8b4a878`, quoted there so the
test can prove it is redacted, and a `"private_key"` hash key in a secrets-mask
test. The gate's `secret_in_source` law flagged this ledger for repeating that
shape, which is the law working: the shape is not reproduced here. The largest blobs are a
30 MB mp3 and three 18–19 MB mp4 files under `STUDIO`, which is why `.git` is
563 MB. Authors: anon987654321 1,875, gktepsta 345, openhands 203, Z user 114,
Claude 19.

## Pass 1, 2026-12-18, head 2332cf2

One model, this agent, seated as the reviewer. Advisory only: no ballot here
closes a consequential repair.

Mechanical survey: `bin/master fix MASTER` reported 0 findings over 219 files,
26 directories, depth 5, 6 single-child directories, 1 identical-content group,
23 late requires. The group is `MASTER/CLAUDE.md == MASTER/QWEN.md`, both written
by `Constitution` and asserted in `test_constitution.rb`, so the duplication is
the generator's output for two readers. Every late require is in `lib/master.rb`
ahead of the parser binding, where it belongs.

Repaired:

- `Scan.allowances` raised `NoMethodError` on an empty or non-mapping file
  because `nil.to_h` has no receiver. It now reads empty as no allowances and
  raises `ArgumentError` naming the file for anything that is not a mapping.
- `ParserBinding.broken?` called `Nokogiri::HTML5` unconditionally, so a build
  without HTML5 would have failed `require "master"`. It now reports healthy
  when the constant is absent.
- The prompt named principles by id with nothing checking the ids. `test_fix.rb`
  now asserts that every id `Fix::EXHAUSTIVE` names exists in the constitution,
  and that no line of the prompt repeats verbatim.

Refused: consolidating the prompt. Measured, it is 134 lines and 1,457 words with
0 duplicated lines and 0 duplicated sentences; 24 of its 30 ALL-CAPS tokens are
constitution principles and the other 6 are verdict or section words. Each
section covers a different medium, so a merge would drop a requirement, and the
result cannot be re-verified here because the gate has no model.

Refused: a history law inside `Scan`. The gate reads the working tree; a
regression law needs a base revision, which is the runner's `known_failures.yml`
ledger and `git diff`, not the scan.

Refuted from the review that prompted this pass: GitHub resolves from this
sandbox, publication works, and the history is fully auditable after
`--unshallow`. The pass that reported those as blockers measured a different
host.

Measured after the repairs: five trees `PASS 0 findings, 0 unmeasured`; suite
1,206 runs and 14,794 assertions; contracts 145 files and 722 runs, 0 red, 1
inconclusive for the unprovisioned Ruby 3.4.

## Pass 2, 2026-12-18, head 1c32e2f

Repaired: `lint` built its own accounting and counted every binary file as
unmeasured, so `bin/master lint image.png` reported INCONCLUSIVE while
`bin/master check image.png` reported PASS on the same bytes. Both commands now
share `observed_note` and the same arithmetic, and `test_lint.rb` holds the
binary case.

Verified, no change needed: council enforcement already holds. `review_patch`
refuses a consequential patch with no separately configured models
(`INDEPENDENCE_GAP`), accepts three KEEP votes, refuses one REJECT, and refuses a
patch that changed after the ballots were cast (`test_council.rb`). `parallel?`
requires three distinct model labels and three distinct objects.

Refuted: redundant architectural documentation. `ARCHITECTURE.md` and
`MASTER/AGENTS.md` share 0 substantive lines of 38 and 277. What was wrong was
the counts: MASTER 244 to 254, RAILS 3,847 to 3,840, STUDIO 236 to 235,
`__shared` 668 to 673, `brgen` 1,869 to 1,865, `amber` 574 to 569, `bsdports`
230 to 224. They are corrected, and the document now names the commit it was
measured at and the command to re-measure instead of "at the time of writing".

Refused: consolidating RAILS. It is 3,840 files, 738 of whose tests need Rails, a
database and simplecov, none of which this host provisions. A consolidation
cannot be verified here; the gate and the 145-file contract suite already hold
what can be measured.

## Pass 3, 2026-12-18, host replaced under head a5c82e3

The sandbox was rebuilt between passes and came back with no Ruby, no zsh, no
ksh, no libvips runtime and no ferrum. The suite read 6 failures and 8 errors,
none of them code: each was a package the old image had. The attributions were
proved by removing the package again and rerunning the file. Without `zsh`,
`test_tools.rb` fails 4 of 40 and `test_tool_gates.rb` 1 of 24. Without
`libvips42`, `test_rails_capture.rb` raises `Could not open library 'vips.so.42'`
in six cases and fails one more on an expected `ArgumentError`. Without `ferrum`,
`test_probe.rb` cannot resolve a host. With `ruby ruby-minitest rake
ruby-nokogiri ruby-webrick ruby-dev build-essential libssl-dev zsh ksh libvips42`
and `ferrum sass-embedded ruby-vips`, the suite is 1,206 runs and 14,797
assertions with 0 failures, 0 errors and 0 skips, and the contracts are 145 files
and 722 runs with 0 red and the one toolchain inconclusive.

The recipe is now in `MASTER/AGENTS.md`. The document already described the
pinned lane, but its first step is a Ruby script and it assumed a system libvips
that a bare Debian 13 does not have, so the gap between "fresh image" and "green
suite" had no written path.

Audited and left alone: no test file is green on nothing. Each of the 72 files
was run alone and every one asserts; the totals match the aggregate run exactly,
1,206 runs and 14,797 assertions. The RAILS runner already refuses the same
failure mode in code, turning zero assertions into a non-pass and requiring
`assertions.positive?` in its ledger row.

## Pass 4, 2026-12-18, the pin was below the contract's floor

`RAILS/.rubocop.yml` targets Ruby 3.4 and `rails_stack_contract_test.rb` refuses
a runner older than that target, while `script/bootstrap-ruby` pinned 3.3.8. The
pinned lane therefore could never pass the contract it ships: the gap was
structural, not a missing package, and it surfaced every run as the one
INCONCLUSIVE the suite carried.

Repaired at the owner: the pin is now 3.4.13 with the published digest
`d0d3bf3d…`, the same version an earlier offline receipt in `TODO.md` already
ran. `test_run_suite.rb` no longer hardcodes `3.3.0` for the ABI directory; it
reads `BootstrapRuby::ABI`, so the next pin moves one constant instead of a test.
Measured under a user-space 3.4.13: MASTER 1,206 runs and 14,848 assertions, 0
failures, 0 errors, 0 skips, and the contracts 145 files and 722 runs with 0 red
and no inconclusive. Under the system 3.3.14 the same contracts report the one
INCONCLUSIVE, which is the evidence that the pin was the cause.

Remaining BLOCK with no fix in this lane: `/fix` needs a model and none is
configured, so `bin/master status` reports "model none configured". The attended
relay is the authorized route and the host agent is the only model available.

## Pass 5, 2026-12-18, the relay session found a copy it could not move

The first attended relay session (`/fix` over RAILS, host agent as model) surveyed
three admitted service tests and found `with_env` byte-identical in all three.
Extraction to `RAILS/__shared/test/env_overrides.rb` was refused, "outside
admitted repair scope", and the session restored the files and reported
INCONCLUSIVE with the blocked repair named. That verdict is correct for a session
whose admission covers three files.

The operator finished the repair the session named: one `EnvOverrides` module,
required and included by the three tests, three copies deleted, two empty
`private` sections removed with them. Rails 8.1.4.1 was installed for the user
space Ruby so the tests could run rather than only parse: 7 + 6 + 3 runs, 0
failures, 0 errors. The gate reads 3,841 measured files with 0 findings and the
contracts stay at 145 files and 722 runs with 0 red.

The lesson for the mission generator: a shared test helper is the natural owner of
a helper that three tests copy, so scope that admits the three tests should admit
the test support directory too, or the same INCONCLUSIVE recurs on every pass.

The repository ruleset `Disallow branch creation` covers `~ALL` refs with no
bypass actor, so the pull-request route that MAIN_PUBLICATION_AUTHORITY prescribes
cannot be taken here: only `main` accepts a push. The operator's PAT authorizes
that push for this session, and the change it carries was written and measured by
the operator, not by the relay model, whose only write attempt was refused.

## Pass 6, 2026-12-18, the duplicate metrics are not defects

The admitted architecture reports 62 identical groups, 98 excess paths and 62
method clones over RAILS. Every group was enumerated and read. They divide into
three kinds and none is a repair target:

Per-app configuration and migrations. `.rubocop.yml`, `bin/rake`, `bin/ci`,
`config/storage.yml`, `config/cache.yml` and each app's own migration history are
owned by that app's deploy root. brgen, amber and bsdports deploy separately, so
sharing one file would couple their releases and break PRESERVE_FIRST.

Visitor-visible capture artefacts. `MASTER/tools/rails/operator/capture.rb` crawls
public GET links from the domain root as a visitor. Three authenticated bsdports
routes therefore photograph the sign-in gate, byte for byte, and the read of
`screenshot_bsdports_account.png` shows "Logg inn for å fortsette". The identity
is the capture working as designed, not stale evidence, and deleting those files
would remove the record that a visitor meets a gate there.

Real duplication, repaired. The three service tests copied `with_env`; that
extraction is pass 5.

Nine identical screenshot groups, eleven cross-app groups and fifty-one same-app
groups are accounted for above. A future session that sees the same counts should
read this entry before deleting anything.

## Pass 7, 2026-12-19, all five trees under the relay seat

Operator direction: run `/fix` full over MASTER, RAILS, OPENBSD, STUDIO and BIZ
with this session's LLM as the main model, then publish. Constitution v1.6.14
(blob `16c4b3f3fc55`, SHA-256 `6b67a4eb3a07`, 1,142 lines) read before work;
head `6ecd788` plus the working tree this pass carried.

Native `/fix` still refuses for want of a model: `bin/master fix <tree>` reports
`INCONCLUSIVE no model configured; 0 findings listed, nothing repaired` and
`model0: no authorized free route; check only`. The protocol was therefore run by
hand, with one model seated as `relay:openhands`. `distinct_models` is 1: the
roster is advisory, its agreement is not independent evidence, and no ballot here
closes a consequential repair.

Mechanical baseline, `bin/master fix <tree>` check-only: MASTER 242 files and 0
findings with 40 intentional fixtures preserved; RAILS 0 findings with 99
duplicate excess paths and 177 excess methods, the groups pass 6 already read;
OPENBSD 73 files, STUDIO 241, BIZ 12, all 0 findings. `master check` over the same
trees reports 242, 3,894, 73, 241 and 12 measured files, 0 unmeasured, 0 findings.

Lane: Debian 13 sandbox, off-host. Ruby 3.3.14 system, plus 3.4.7 built at
`/opt/ruby-3.4` with psych, sass-embedded, ruby-vips, webrick and ferrum, because
`RAILS/.rubocop.yml` sets `TargetRubyVersion: 3.4` and the contract suite refuses
to report from an older runner. Chromium 156, ffmpeg 7.1.6, poppler-utils,
shellcheck. No production host was touched, no live service was called, no
provider was called.

Repaired, each with the evidence that named it:

1. `MASTER/checks/lib/source/domain_alignment.rb` read `RADIO_SUBDOMAINS` from the
   registry, which renamed it to `PLAYLIST_SUBDOMAINS` when `playlist` became
   canonical. `parse_registry_subdomains` raised `missing RADIO_SUBDOMAINS in
   domain_registry.rb`, so `domain_align` failed before it measured anything and
   silently stopped being release evidence. It now reads `PLAYLIST_SUBDOMAINS`,
   and `test_ingress_check.rb` gains a contract that compares every parsed list
   against the constants `Brgen::DomainRegistry` defines, so the next rename fails
   in the suite rather than in a deploy check. Observed: `integrity0: domain_align
   PASS` after the repair; the earlier run raised.
2. `BIZ/PDF_MANIFEST.md` linked `../../SWEEP.md` from `BIZ/`, which resolves
   outside the checkout, and `SWEEP.md` is gone by policy. It now points at
   `../MASTER/COUNCIL_LOGS/sweep_critique_02203f7.md`. Five tracked links resolved to
   nothing before the pass; none do now.
3. `OPENBSD/mirror/usr/local/bin/resource_guard.sh` declared `EMERGENCY=` and
   never used it, and its PATH comment said the guard starts `emergency_cpu.sh`.
   Core restart is deliberately disabled at `LOAD_CRIT` (the script's own comment
   says so), so the assignment and the parenthetical were both false. Removed;
   shellcheck's `SC2034` for the file goes to zero.
4. `STUDIO/dilla/data/dilla.json` reported engine version `4.4.0` against
   `Dilla::VERSION` and `grooves.json` at `4.7.0`. Corrected.
5. `STUDIO/selfie/receipts/unblock-receipt-2026-11-22.md` linked
   `PREFLIGHT_RECEIPT.json`; the tracked file is `preflight_receipt.json`.
6. `ARCHITECTURE.md` carried file counts measured at `1c32e2f`. Refreshed at
   `6ecd788` and re-verified line by line: MASTER 282, RAILS 3,894 (shared 678,
   brgen 1,877, amber 574, bsdports 229, master 28), STUDIO 241. The brgen engine
   list gains `tv` (83) and playlist drops to 99, which is the current layout, not
   a loss of files.
7. `RAILS/TODO.md` linked `[RAILS README](README.md)`; RAILS has no README. The
   link now names `OPERATOR.md`, which is the tracked document that describes the
   native owners and release boundary.
8. `OPENBSD/TODO.md` gains item 7 for a gap this pass verified: `city_subdomain_for
   (:playlist, entry)` returns `playlist`, and `city_network_href` builds every
   city link from it, but only `brgen.no` has a `playlist` record. The other ten
   live apexes carry `radio` only in the zones, the relayd keypairs and the ACME
   names, so a playlist link leaves the visitor on a host that does not resolve.
   The item names the three files that must change together and keeps `radio` as
   the legacy alias. No configuration was changed.

Measured after the repairs. MASTER suite: 1,287 runs, 15,202 assertions, 0
failures, 0 errors, 1 skip on 3.3.14; 1,287 runs, 15,123 assertions, 0 failures, 0
errors, 11 skips on 3.4.7. RAILS contracts: 151 files, 0 red, 0 inconclusive, 0
ledger violations on 3.4.7; on 3.3.14 the same suite leaves
`rails_stack_contract_test.rb` red on its own guard ("contract runner Ruby is
older than the lint target"), which is the guard working and not a code defect.
STUDIO dilla: 208 runs, 3,635 assertions, 0 failures. BIZ: the eight HTML sources
were printed to PDF with Chromium and `verify.rb --compare` passes all eight
pairs with 98.7–99.5% lexical overlap and the financing arithmetic checked; the
PDFs are untracked build artifacts and the manifest's byte counts differ by
producer, as it says they may. Links, anchors, JSON, YAML, Ruby syntax and
shellcheck over the tracked scripts are clean apart from declared fixtures and
ksh/zsh idioms shellcheck cannot parse.

Refused, with reasons: `known_failures.yml` stays empty rather than registering
`rails_stack_contract_test.rb` — under the pinned target Ruby it is green, so an
entry would be the lie the runner is built to catch. The integrity chain was not
rewired; its `production`, `frontend` and `falcon` checks fail here for want of
built CSS and `bundle`, which is environment, not code. No detector was added or
silenced. BIZ's PDF hashes were not rewritten from this lane's producer.

Publication: the repository ruleset `Disallow branch creation` (`~ALL`, no bypass
actors) still refuses every branch push, so the pull-request route is closed. The
operator directed direct publication to `main` and supplied the credential; this
pass records the exception rather than hiding it.

Open after this pass: the ten playlist hosts in `OPENBSD/TODO.md` item 7, the
toolchain gap that keeps the contract suite from reporting on the system Ruby, and
the native `/fix` model route. None is repairable from this lane without authority
this seat does not hold.
