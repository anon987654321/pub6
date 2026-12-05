# MASTER v6

MASTER v6 is a portable constitution for AI-assisted software work.

## Quick start

### Use the constitution as a prompt

Copy `constitution.yml` into your model's system prompt, then give it a task
with a declared scope. See the [pure-prompt example](examples/pure_prompt.md).

### Check a completion report

From a Git checkout of this repository, run this example with Ruby and Git.
It records the output and exit status of checking whether `constitution.yml`
is tracked.

```sh
ruby -rjson -ropen3 -e '
  output, status = Open3.capture2e("git", "ls-files", "--error-unmatch", "constitution.yml")
  puts JSON.generate(
    claims: [{ kind: "completion", text: "constitution.yml is tracked", evidence_id: "tracked" }],
    commands: { tracked: { exit: status.exitstatus, output: output } }
  )
' | ruby bin/check --task 'Scope: constitution.yml. Confirm it is tracked.' --evidence /dev/stdin
```

The example returns `PASS` when Git confirms the file is tracked. To check a
saved report, pass its path as `--evidence evidence.json`. Each completion
claim needs text and an `evidence_id` that points to a command
receipt with an integer `exit` status and nonblank `output`. A linked nonzero
exit yields `FAIL`. A scoped report with missing or incomplete evidence yields
`INCONCLUSIVE`. Claims must be an array of typed objects; malformed rows do
not disappear from an otherwise valid report. A nonempty `Scope:`, `Files:` or
`Paths:` declaration, or a `/fix` request selecting known domains, declares
intent only. Verify that the command and its output prove the specific claim
and that the actual source scope was resolved.

The checker prints a JSON verdict. A missing task or invalid command-line
arguments yield `REFUSED`. Unreadable evidence, malformed JSON, and duplicate
JSON keys yield `INCONCLUSIVE`. The exit code is `0` for `PASS` and `1` for
other verdicts.

Ruby callers may use string or symbol keys. A name supplied in both forms
counts as a duplicate, including command receipt IDs.

## Design principles

1. **The constitution is the product.** One small, readable file an LLM can hold and obey.
2. **Machinery is optional.** Detectors, journals, ledgers, and multi-pass loops may exist; they are not required for MASTER to be present.
3. **PRESERVE_FIRST** is the golden law.
4. **Evidence over narrative.** Missing proof is INCONCLUSIVE or REFUSED, never PASS.
5. **Smallest effective change.** Complexity must earn its place.
6. **One owner** for every piece of knowledge or policy.

## Files

- Normative core in [`constitution.yml`](constitution.yml)
- Operator card in [`AGENTS.md`](AGENTS.md)
- Optional working methods and craft guidance in [`PLAYBOOK.md`](PLAYBOOK.md)
- Historical Law statements and principle map in [`REFERENCE.yml`](REFERENCE.yml)
- Optional Ruby checker in [`lib/minimal_master.rb`](lib/minimal_master.rb)
- Constitution and checker tests in [`test/`](test/)

## Repair with a coding agent

Give the agent the constitution, relevant playbook sections and access to the
actual target repository. A request such as `/fix MASTER OPENBSD STUDIO BIZ`
selects those domains; it is not an executable shell command. See the
[multi-domain workflow](PLAYBOOK.md#applying-fix-to-multiple-domains) and
domain guidance for [MASTER](PLAYBOOK.md#applying-fix-to-master),
[OPENBSD](PLAYBOOK.md#applying-fix-to-openbsd),
[STUDIO](PLAYBOOK.md#applying-fix-to-studio),
[BIZ](PLAYBOOK.md#applying-fix-to-biz) and
[RAILS](PLAYBOOK.md#applying-fix-to-rails).
Pub6 does not provide an executable /fix command, browser or application.
A successful receipt check does not establish semantic or visual acceptance.

## Relationship to pub5

pub6 is a clean-slate redesign after lessons from pub4 and pub5. Clear
constraints and a capable model are enough to use MASTER. Additional enforcement
is optional. See the [design rationale](DESIGN.md).

## Status vocabulary

`PASS` · `FAIL` · `INCONCLUSIVE` · `REFUSED`

These four values are closed. No other status words are used for claims about work done.
