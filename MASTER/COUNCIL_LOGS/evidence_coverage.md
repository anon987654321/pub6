# Evidence coverage ledger

One subject: what the gate can measure, and what it says when it cannot. Append
here when coverage changes; do not open a new file for each session.

## 2026-12-18 — binaries measured, toolchain named, parser probed

Before this session the gate reported `INCONCLUSIVE` on two trees for reasons
that never changed: 419 RAILS and 14 STUDIO files were skipped as binaries, 3 and
2 more as oversized, and the RAILS contract suite carried one red that was really
a host fact.

- `Scan` now observes a binary instead of skipping it: magic-byte type, byte
  size, SHA-256. `STUDIO` reads `235 measured (16 at binary level)`, `RAILS`
  `3853 measured (421 at binary level)`.
- An oversized text file is read by digest only when
  `MASTER/scan_allowances.yml` declares it with a reason, and
  `test_scan_binaries.rb` fails a row whose file is missing, readable, or binary.
  One row exists: the vendored MapLibre bundle.
- `RAILS/test/run_all.rb` classifies a red whose own assertion names the runner's
  Ruby as `INCONCLUSIVE ... provision Ruby 3.4 (runner 3.3.14)` and asks for no
  `known_failures.yml` entry. The requirement is read from
  `RAILS/.rubocop.yml`, the only declaration of the target.
- `Master::ParserBinding` probes CSS translation at load and
  `test_parser_binding.rb` fails when the probe fails, so the libxml2 binding is
  one line instead of one red run in three.

Measured after the change: five trees, `PASS 0 findings, 0 unmeasured`; RAILS
contracts `145 file(s), 721 runs, 0 red, 1 inconclusive (toolchain required)`;
MASTER suite `1202 runs, 14770 assertions, 0 failures`.

A fresh clone of `d0e95be` repeats every figure above on its own copy, so the
coverage is a property of the tree and not of this working directory.

## What still cannot be measured here

- The Rails app suites need `simplecov` and a database. No brgen, amber or
  bsdports view test runs in this sandbox; the failure reads as a missing gem,
  not as a code defect.
- A binary is typed and digested, never parsed. Its laws are the manifest row,
  the size and the digest, and the summary says `at binary level` so no reader
  mistakes that for a content review.
- The 3.4 lint target stays unmet until the host provisions it. The contract
  says so once per run and stops there.
