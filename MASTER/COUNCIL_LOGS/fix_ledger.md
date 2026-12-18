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
