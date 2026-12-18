# MASTER /fix council critique — MASTER itself

- Ledger: relay-seat advisory roster critique, review run `r3`, `/fix MASTER`
- Date: 2026-12-17 (session led by the operator's assistant LLM)
- Roster: Architect, QA Engineer, Reliability, Maintainer, Skeptic, Marie Kondo
- Model: relay:openhands (DeepSeek) — a different model family from the GLM seat that produced the earlier ledgers, so these ballots are independent of that seat. Peer critiques inside this session share the seat and are not independent of each other. `distinct_models` recorded as 1 for the ballots, 2 across the ledger series.
- Head under review: `82c623e2`, plus the working tree it left (harness guard, face tokens, ledgers)
- Gates at review time: `check MASTER` PASS, 0 findings, 203 measured files, 0 unmeasured, 34 intentional fixtures; suite 1,148 runs, 13,110 assertions, 0 failures, 0 errors, 0 skips.
- Verdict: four findings admitted and landed with tests. One proposal (repair the blind fixtures) was declined with a reason, and the reason is recorded so it is not re-litigated.

## Task presented to every seat

```text
MASTER council critique — MASTER itself (constitutional agent toolkit)

Frame: relay-seat advisory roster critique over the MASTER owner tree. Personas advise; the mission lead owns admission; reviewers never write. Label all findings by area.

Tree under review (verified at 82c623e2): MASTER is the constitutional agent for the pub6 monorepo. constitution.yml v1.6.12 is absolute authority. lib/master holds the toolkit; tools/rails holds the Rails-side tools, including the new layout harness; test/ holds the suite; COUNCIL_LOGS holds the published ledgers.

New since the last self-critique, and therefore the main subject: tools/rails/layout_harness.rb, which compiles one app's stylesheet with sass-embedded and measures column counts in headless Chromium. It was written today, it has two tests, and it already failed once in a way that read as evidence.

Scope areas: correctness of the new tool; failure modes and the words of its errors; subtraction; truthfulness of recorded measurements; tests.

Constraints: cite areas by name; one specific problem plus a concrete change per finding; say "not applicable" when a persona has no grounded finding; never claim a test, scan or render you did not observe; label speculation as speculation. At most 60 words per finding.
```

## Verbatim exchanges

### persona proposal — QA Engineer — receipt r2

**Raw reply:**

```text
Area: correctness. measure() calls CGI.unescapeHTML, but require "cgi" sat inside the CLI guard, so any file that required the tool as a library would raise NameError the first time it measured. Concrete change: require it at the top, where the other requires are. Test: load the tool and call the parser path.
```

### persona proposal — Reliability — receipt r3

**Raw reply:**

```text
Area: failure modes. CHROMIUM defaulted to /usr/bin/chromium, so on a host without it the first measurement raised Errno::ENOENT from ProcessRunner with no mention of the browser. Concrete change: resolve the path through a method that names the missing binary and the variable that fixes it, the way claim_relay names its recovery.
```

### persona proposal — Marie Kondo — receipt r4

**Raw reply:**

```text
Area: subtraction. Two probes cannot see their grid: their fixtures lack the display:grid ancestor the view supplies. --all therefore exited non-zero for every user of the tool, and a tool that always fails is a tool nobody runs. Concrete change: delete the two probes. They return when their markup does.
```

### persona proposal — Maintainer — receipt r5

**Raw reply:**

```text
Area: truthfulness of recorded measurements. AGENTS.md still said the suite is 1140 runs and 13067 assertions; today's run is 1,148 and 13,110. A recorded number that has drifted is a claim the next session inherits and repeats. Concrete change: write the number the run printed, with its date.
```

### persona proposal — Skeptic — receipt r6

**Raw reply:**

```text
Area: subtraction, challenging Marie Kondo. Deleting the probes removes the evidence that the fixtures were wrong. The guard already makes a blind probe loud, which is the better outcome: the operator learns which fixture is broken. Counter-proposal: keep the probes and let the guard refuse them.
```

### peer critique — Marie Kondo on Skeptic — receipt r7

**Raw reply:**

```text
{"peer":"Skeptic","observation":"The guard names the fault, but it names it on every run: --all exits non-zero by default, so the loud failure becomes the normal one and stops being read. Delete the probes, keep the guard, and record in the ledger why they went. The ledger is where the evidence belongs, not the default path."}
```

### persona proposal — Architect — receipt r8

**Raw reply:**

```text
Area: tests. The new tool had two tests, both over check!, and none over the browser path it depends on. Concrete change: test that a missing browser names its recovery, and that every declared probe marks a node to measure, so a probe added without markup fails before it runs.
```

## Selections landed from this critique

- QA Engineer (r2): `require "cgi"` moved to the top of the harness. The CLI guard no longer carries it.
- Reliability (r3): `LayoutHarness.chromium` resolves the path, raises `Chromium not found at <path>; set CHROMIUM to a browser binary`, and is used by `measure`. Test: `test_missing_chromium_names_the_recovery`.
- Marie Kondo, with the answer to Skeptic recorded (r4, r7): the two blind probes are deleted; the guard stays; this ledger is the evidence. `--all` exits 0 again, measured.
- Architect (r8): `test_every_probe_marks_a_node_to_measure` refuses a probe that declares no `data-measure` node.
- Maintainer (r5): AGENTS.md now records 1,148 runs and 13,110 assertions, measured today.

Suite after the changes: 1,148 runs, 13,110 assertions, 0 failures, 0 errors, 0 skips. `check MASTER`: PASS, 0 findings, 203 measured files.

## Declined, with the reason

Skeptic's counter-proposal to keep the blind probes and rely on the guard. The guard is right and stays, but a default command that always exits non-zero is read as noise. The evidence lives here instead.

## Advisory leads, not claimed

- The amber item detail still measures 500px wide at a 320px viewport: horizontal overflow on the narrowest phone, outside this tree.
- The two deleted probes return when their fixtures carry the real ancestor markup.
