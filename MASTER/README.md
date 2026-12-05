# pub6 — MASTER v6

Minimal constitutional agent.

MASTER is one of five first-class root trees in pub6, the successor to pub5. This runtime is a simplified implementation; full pub5 feature parity remains unverified.

**Start here:** [`CORE.md`](CORE.md) · [`constitution.yml`](constitution.yml) · [`AGENTS.md`](AGENTS.md) · [`MASTER_RUNTIME_REVIEW.md`](MASTER_RUNTIME_REVIEW.md) · [`PLAYBOOK.md`](PLAYBOOK.md)

## Design principles

1. **The constitution is the product.** One small, readable file an LLM can hold and obey.
2. **Machinery is optional.** Detectors, journals, ledgers, and multi-pass loops may exist; they are not required for MASTER to be present.
3. **PRESERVE_FIRST** is the golden law.
4. **Evidence over narrative.** Missing proof is INCONCLUSIVE or REFUSED, never PASS.
5. **Smallest effective change.** Complexity must earn its place.
6. **One owner** for every piece of knowledge or policy.

## What is core vs cargo

| Layer | Paths | Budget / status |
|-------|--------|-----------------|
| **Constitutional core** | `constitution.yml`, `AGENTS.md`, `CORE.md` | Normative; < 600 lines target for the constitution |
| **Optional runtime** | `bin/master`, `lib/master/`, `lib/minimal_master.rb`, core `test/` | ≤ 3,000 lines, ≤ 25 files, no gems (`test/test_budget.rb`) |
| **Product trees (cargo)** | `RAILS/`, `OPENBSD/`, `STUDIO/`, `BIZ/` | Optional ported workspaces; **not** MASTER; **not** in the runtime budget |

The constitutional core can be used independently, but the product trees are integral to pub6 and must not be removed. Paths to the runtime below are relative to MASTER/ unless stated otherwise.

## Modes of use

| Mode | What you need | What happens |
|------|---------------|--------------|
| Pure prompt | `constitution.yml` + capable LLM | Model acts as MASTER |
| Light enforcement | + `lib/minimal_master.rb` | Absolute rules checked against supplied evidence |
| Runtime | + `bin/master`, Ruby 3.3, no gems | Tools leave receipts; receipts, not the model, decide PASS |

## Runtime

```
bin/master             interactive; /fix, /check, /status, /prompt, /quit
bin/master fix [paths] repair paths, else uncommitted changes, else the tree
bin/master check       detectors only; no model, no changes
bin/master prompt      print the constitution to paste into any model
```

`MASTER_MODEL=provider:model` picks the model. Without a model, `fix` lists findings and changes nothing.

Enforced in code:

- PASS stands only if receipts show an observation, and a passing check after the last change.
- Writes stay inside the project, never touch `constitution.yml` or `.git/`.
- Destructive commands are refused; broader commands need approval (`MASTER_YES=1`).
- Runtime stays within 3,000 lines and 25 files.

Core dogfood from the repository root (not cargo):

```sh
MASTER/bin/master check MASTER
rake -f MASTER/Rakefile test
```

## Relationship to pub5

pub5 became a large constitutional *runtime* (3000+ files). pub6 returns to the original insight: clear constraints + a strong model are the source of power. Enforcement machinery is demoted to optional implementation.

## Status vocabulary

`PASS` · `FAIL` · `INCONCLUSIVE` · `REFUSED`

Closed set. No other status words for claims about work done.
