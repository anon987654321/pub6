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
(blob `16c4b3f3fc55`, SHA-256 `6b67a4eb3a07`, 1,142 lines) read before work; head
`2aba6a1e`, with the four commits that followed it (`7343c537`, `14214a29`,
`c72d7d6a`, `f4ba488c`) already in the tree this pass measured.

Native `/fix` still refuses for want of a model: `bin/master fix <tree>` reports
`INCONCLUSIVE no model configured; 0 findings listed, nothing repaired` and
`model0: no authorized free route; check only`. The protocol was therefore run by
hand, with one model seated as `relay:openhands`. `distinct_models` is 1: the
roster is advisory, its agreement is not independent evidence, and no ballot here
closes a consequential repair.

Mechanical baseline, `master check <tree>` before the repairs: MASTER 242 files
and 2 findings, RAILS 3,894 and 0, OPENBSD 73 and 4, STUDIO 257 and 13, BIZ 12 and
0. The MASTER suite was red in five places and the RAILS contracts could not
report from the system Ruby.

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
   `../MASTER/COUNCIL_LOGS/sweep_critique_02203f7.md`.
3. `OPENBSD/mirror/usr/local/bin/resource_guard.sh` declared `EMERGENCY=` and
   never used it, and its PATH comment said the guard starts `emergency_cpu.sh`.
   Core restart is deliberately disabled at `LOAD_CRIT` (the script's own comment
   says so), so the assignment and the parenthetical were both false. Removed;
   shellcheck's `SC2034` for the file goes to zero.
4. Root projections. Commit `7343c537` deleted `MAP.md` and `ARCHITECTURE.md` from
   the root while `MASTER/test/test_budget.rb` still allowlisted them, which is
   the one combination the budget refuses: a root file named as an intentional
   entry and absent from the tree. Both documents are restored — `ARCHITECTURE.md`
   with its file counts re-measured at `2aba6a1e` (MASTER 282, RAILS 3,894, OPENBSD
   73, STUDIO 257, BIZ 12) and `MAP.md` with the routing table the ledger's pass 6
   recorded — and the allowlist is unchanged, because the entries are true again.
5. OPENBSD `STRICT_SHELL`, four findings. `declutter-hygiene.sh`, `ports-import.sh`
   and `purge-deleted-users.sh` carried their `scan: intentional` receipt after the
   first command, where the detector cannot see it; the receipt now sits above the
   shebang-adjacent header, where the law reads it. `prune-guests.sh` had no strict
   mode at all and now opens with `set -eu`. Observed: OPENBSD 4 findings to 0,
   `shellcheck -s ksh` reports only `SC2016` infos for the deliberately
   single-quoted Ruby the scripts pass to `ruby -e`, and `sh -n` parses all four.
6. STUDIO `BOUNDED_LOAD`, thirteen findings, all `ruby_long_method` between 26 and
   64 body lines. Each is a dispatcher whose length was the count of its cases, not
   a knot: `Fx.chain` now names the argument-free units in `PLAIN_UNITS` and hands
   the rest to `build_unit`; `SoundFont.fetch_assets!` splits into `fetch_one`,
   `vintage_soundfont!` and `record_digest!`; `SampleOps.loop_up` splits into
   `validate_loop!`, `target_frames_for`, `tile_pcm`, `copy_frames!`,
   `crossfade_gain` and `normalise_pcm`; `dilla.rb` splits
   `apply_sample_command` (three spec builders), `dispatch` (three command
   helpers), `help_text_take_commands` (the flip section is its own heredoc),
   `techno_note_events` (grid events, profile events), `arrange` (`arrange_note`)
   and `apply_sample_flip!` (`sample_flip_levels`, `sample_flip_motif!`,
   `sample_flip_chops!`). Nothing was renamed, reordered or retuned: the FX chains
   for all twelve racks plus an unknown rack are byte-identical to the pre-pass
   file's output, the help text is byte-identical, and the sample loop remains
   frame-exact under its own test.
7. The release gate's recorded bytes. `7343c537` changed eight files whose SHA-256
   `Deploy::FleetRelease` pins as the reviewed desired state — `etc/doas.conf`,
   `etc/rc.d/{amber,bsdports,amber_jobs,brgen_jobs,bsdports_jobs}`,
   `usr/local/libexec/rails-task.ksh` and `usr/local/man/man8/vps-deploy.8` — and
   did not re-record them, so four `test_rails_release` cases failed and the gate
   would have refused its own tree. The diff is the commit's stated work: `doas`
   narrows `keepenv` to `setenv { PATH }`, the launchers gain
   `set -euo pipefail` and a `no Bundler found` guard, the man page moves to
   `.Dl`. Only the desired hash moved; every installed preimage is unchanged.
8. `.githooks/pre-commit` still allowed `.cursorlaws` and `.cursor/rules/master.mdc`
   as constitution projections. `f4ba488c` deleted the second one and the
   constitution stopped listing either; `test_probe` pins the hook's list to
   `Constitution::ENTRY_PATHS` outside MASTER, so the hook now names only
   `.github/copilot-instructions.md`.
9. `STUDIO/TODO.md` gains item 7 for the gap this pass could not close:
   `7343c537` deleted `dilla/test/trym_defaults_test.rb`, and its failure — the
   closed-hat gate finishing before the next humanized sixteenth — was evidence
   that has now been removed rather than fixed.

Measured after the repairs. `master check` over the five trees: MASTER 242 files
and 40 intentional fixtures, RAILS 3,894 (421 at binary level, 1 by declared
allowance), OPENBSD 73, STUDIO 257 (17 binary), BIZ 12 — 0 findings, 0 unmeasured.
MASTER suite: 1,287 runs, 15,142 assertions, 0 failures, 0 errors, 1 skip on Ruby
3.3.14. RAILS contracts: 151 files across four workers, 0 red, 0 inconclusive, 0
ledger violations on 3.4.7. STUDIO dilla: 192 runs, 47,690 assertions, with 4
failures and 2 errors confined to `test_soundfont_test.rb`, which wants a cached
bank and `fluidsynth` this lane does not have; the same file reports the same 4
failures and 2 errors on the pre-pass bytes, so the refactor neither caused nor
hid them. BIZ `verify.rb`: PASS, 8 document pairs, financial arithmetic checked.
Ruby syntax, JSON, YAML and the edited shell scripts are clean apart from declared
fixtures and the `SC2016` infos above.

Refused, with reasons: `trym_defaults_test.rb` was not restored, because the file
is gone from this shallow clone and reconstructing a test from its failure message
would manufacture evidence. `known_failures.yml` stays empty rather than
registering `rails_stack_contract_test.rb`, which is green under the pinned target
Ruby. The integrity chain was not rewired; its `production`, `frontend` and
`falcon` checks fail here for want of built CSS and `bundle`, which is environment,
not code. No detector was added or silenced.

Publication: the repository ruleset `Disallow branch creation` (`~ALL`, no bypass
actors) still refuses every branch push, so the pull-request route is closed. The
operator directed direct publication to `main` and supplied the credential; this
pass records the exception rather than hiding it. The commits are `884d3ca0`
(links, counts and `ARCHITECTURE.md`) and the one that carries this ledger entry.

Open after this pass: the deleted `trym` test, the ten playlist hosts in
`OPENBSD/TODO.md` item 7, the toolchain gap that keeps the contract suite from
reporting on the system Ruby, and the native `/fix` model route. One change is
recorded but unexercised: `doas.conf` now passes only `PATH` to root, so a shell
that relied on `keepenv` for `HOME` will behave differently on the next deploy, and
no host was available to try it.

## Pass 9, 2026-12-19, the gate the lanes were skipping

Three commits landed after pass 7: `fb544fce` (a fugue slider and melody lane in
`dilla.html`), `0a4fd1f9` (a merge resolving `dilla.rb` against pass 7) and
`7d140c7c` (dilla shelf terms, a revived fx self-test, and the regenerated
contracts). Read the way pass 8 read the day, they show the same three failure
modes with one new one.

1. The constitution was amended inside a merge. `0a4fd1f9` differs from both of
   its parents in `MASTER/constitution.yml`: v1.6.14 becomes v1.6.15, adding
   COUNCIL_SEATS, COUNCIL_EVIDENCE_CLASS, COUNCIL_SHORTLIST and COUNCIL_NO_REPOLL
   plus `/fix` `limits` and `verdict_gates` (blob `f839259b`, governing SHA-256
   `42790aa8beaf`). Its message says "dilla: resolve merge". law0 accepts the
   file and the four agent contracts were regenerated to match, so the tree is
   coherent, but a constitutional amendment has no decision record here, and it
   carries a text defect: the vips paragraph now reads "color handling are
   verified.     Disclose" with five spaces, copied into every generated
   contract. Not repaired in this pass: changing the constitution changes the
   governing digest, and that is a deliberate act, not a `/fix` repair. It is
   recorded in `MASTER/TODO.md`.
2. The duplicate patch did not repeat, but the replay did. The dilla lane branched
   at `2aba6a1e`, before pass 7's commits, so `0a4fd1f9` had to re-resolve
   `dilla.rb` by hand ("keep remote sample spec methods and refactored
   render_frames!"). No test broke: dilla's five failures and one error are
   `ffmpeg` absent from this container (`Errno::ENOENT`), and `test_sample_ops`
   skips for the same reason.
3. The gates that were missing now live where a lane cannot forget them.
   `.githooks/pre-push` refuses a pushed range that records the same patch twice
   (patch-id; merge and empty commits exempt) and runs `master check` over every
   tree the range touches, merge resolutions included. Both bypasses are named
   and explicit: `MASTER_GIT_SKIP_DUP_GUARD=1` and `MASTER_GIT_SKIP_CHECK=1`.
   `MASTER/tools/install_hooks.sh` installs `core.hooksPath`; the hook's own
   comment named `bin/operator hooks`, which does not exist, and an unset
   `core.hooksPath` is how three red landings got through. `test_probe` proves
   both gates against a real fixture history: a patch added, reverted and
   re-added is refused, and a `MASTER/bin/master` stub exiting 1 refuses the push
   until it exits 0.
4. `mov.rb` is retired deliberately. `f4ba488c` deleted it without a word; it
   staged BitTorrent magnet downloads of commercial films, and a repository under
   this constitution should not carry that. The root-entry assertion in
   `test_budget.rb` already refuses its return; this paragraph is the decision
   record the commit message did not give.

Measured: `master check` 244 / 3,894 / 73 / 257 / 12 measured, 0 findings;
`agent-contracts --check` PASS at v1.6.15 (sha `42790aa8beaf`); `test_probe` 8
runs with one error from the `ferrum` gem this container provisions separately;
`test_budget` 4 runs and `test_boot_smoke` 2 runs, no failures. The full MASTER
suite ran 1,289 tests and 14,949 assertions with 36 failures, 9 errors and 13
skips, and none of that is this pass's work: the causes are `zsh`, `vips`,
`ferrum` and `ffmpeg` absent from this container, plus a council-revision cluster
that fails the same way in a worktree at `983b31ea` (five failures and one error
there, five or six here depending on order), so the container, not the commits,
is the variable. This pass therefore claims no green-suite receipt. The container
also lost Ruby between passes; the interpreter behind these receipts was
re-provisioned user-space from Debian's `ruby3.3`, `libruby3.3`, `ruby-minitest`,
`ruby-power-assert`, `ruby-webrick` and `libyaml-0-2`, with `sass-embedded`
installed as a gem so the suite could load `test_layout_harness`.

## Pass 10, 2026-12-19, head 2b73ae1, two passes and a green suite

One model, this agent session, seated through the relay transport
(`relay:openhands` over `MASTER_RELAY_DIR`), so no provider key was used. Scope:
MASTER, 246 files in 27 directories at depth 5, over 146 relay exchanges.

Pass 1 measured all 246 files and returned 0 findings, 0 repairs and 0 bytes
changed (3,010,560 before and after). Pass 2, the cosmetic reading, returned the
same. The engine closed at pass 2 as a verified plateau, not by exhausting its
budget of three passes.

Refused, with reasons:

1. `tools/lane/env_check.sh` states `set -eu` on its second line and
   `set -euo pipefail` after its header. The first is the weaker duplicate of
   the second and governs only a shebang and comments, so removing it would
   change no behavior. It stays: a cosmetic edit would have forced a full
   council patch critique over a zero-behavior change.
2. The vips paragraph defect recorded under pass 9 remains in `MASTER/TODO.md`.
   The governing digest is not a `/fix` repair.

Receipts at this head: `law0` constitution 1.6.15, sha `42790aa8beaf`; `rake
test` 1,302 runs, 15,291 assertions, 0 failures, 0 errors, 0 skips;
`tools/design_tokens.rb --check` PASS; `tools/openbsd/static_dns.rb --check`
PASS. Architecture advisory: 246 files, 27 directories, depth 5, 0 dependency
cycles, 23 late requires, 1 method clone, 1 identical-content pair, 1
duplicate-excess path and 1 duplicate-excess method.

This suite is green here where pass 9 could not claim a green receipt, so the
causes named there were the container's, as that section said. The tree was
clean at `2b73ae1` before the run and after it, so the pass itself had nothing
to push.
