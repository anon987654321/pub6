# MASTER v6

MASTER v6 is a portable constitution for AI-assisted software work.

## Quick start

### Use the constitution as a prompt

Copy `constitution.yml` into your model's system prompt, then give it a task
with a declared scope. See the [pure-prompt example](examples/pure_prompt.md).

### Check a completion report

```sh
ruby bin/check --task 'Scope: lib/foo.rb. Add bar.' --evidence evidence.json
```

Each completion claim needs text and an `evidence_id` that points to a command
receipt with an integer `exit` status and nonblank `output`. A linked nonzero
exit yields `FAIL`. A scoped report with missing or incomplete evidence yields
`INCONCLUSIVE`. Verify that the command and its output prove the specific claim.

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
- Optional Ruby checker in [`lib/minimal_master.rb`](lib/minimal_master.rb)
- Constitution and checker tests in [`test/`](test/)

## Relationship to pub5

pub6 is a clean-slate redesign after lessons from pub4 and pub5. Clear
constraints and a capable model are enough to use MASTER. Additional enforcement
is optional. See the [design rationale](DESIGN.md).

## Status vocabulary

`PASS` · `FAIL` · `INCONCLUSIVE` · `REFUSED`

These four values are closed. No other status words are used for claims about work done.
