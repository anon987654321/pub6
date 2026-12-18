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
