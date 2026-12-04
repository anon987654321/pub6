# pub6 — MASTER v6

Minimal constitutional agent.

This is a clean-slate redesign of MASTER after the lessons of pub4/pub5.

## Design principles

1. **The constitution is the product.** One small, readable file an LLM can hold and obey.
2. **Machinery is optional.** Detectors, journals, ledgers, and multi-pass loops may exist; they are not required for MASTER to be present.
3. **PRESERVE_FIRST** is the golden law.
4. **Evidence over narrative.** Missing proof is INCONCLUSIVE or REFUSED, never PASS.
5. **Smallest effective change.** Complexity must earn its place.
6. **One owner** for every piece of knowledge or policy.

## Layout

```
constitution.yml     # Highest authority — the entire normative core
AGENTS.md            # Short operator / agent card derived from the constitution
README.md            # This file
lib/                 # Optional light enforcement (not required)
test/                # Tests for the constitution and any light code
```

## Modes of use

| Mode | What you need | What happens |
|------|---------------|--------------|
| Pure prompt | `constitution.yml` + capable LLM | Model acts as MASTER |
| Light enforcement | + `lib/minimal_master.rb` | Scope, completion wording, and command receipts checked |
| Full tooling | Future optional packages | Never required for constitutional validity |

Run `ruby bin/check --task 'Scope: lib/foo.rb. Add bar.' --evidence evidence.json`
to check a completion report. Each completion claim needs text and an
`evidence_id` that points to a command receipt with an integer `exit` status
and nonblank `output`. A linked nonzero exit yields `FAIL`. A scoped report
with missing or incomplete evidence yields `INCONCLUSIVE`. The reporter still
needs to verify that the command and its output prove the specific claim.

## Relationship to pub5

pub5 became a large constitutional *runtime* (3000+ files). pub6 returns to the original insight: clear constraints + a strong model are the source of power. Enforcement machinery is demoted to optional implementation.

## Status vocabulary

`PASS` · `FAIL` · `INCONCLUSIVE` · `REFUSED`

These four values are closed. No other status words are used for claims about work done.
