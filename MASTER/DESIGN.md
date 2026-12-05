# DESIGN — Why pub6 exists

Orientation only. Normative text: `constitution.yml`.

## The problem with pub5

MASTER began as a single file (`master.json` / `master.yml`) handed to an LLM. Later it optimized for properties that stay true when model, process, or disk fail — and grew to ~3000 files. Locally reasonable; no longer pasteable.

## The recovery

> Clear constraints + a strong model are the source of power.

The constitution is the product. Enforcement is optional. See `CORE.md`.

## Constitutional vs optional vs cargo

| Kind | Paths |
|------|--------|
| Normative | `constitution.yml`, law corpus (`REFERENCE.yml` / `laws.yml`) |
| Pointers only | `AGENTS.md`, `CORE.md`, `PLAYBOOK.md`, this file |
| Optional runtime | `lib/`, `bin/master`, budget in `test/test_budget.rb` |
| Cargo | `RAILS/`, `OPENBSD/`, `STUDIO/`, `BIZ/` |

Law ids are **UPPER_SNAKE** only (`PRESERVE_FIRST`, `DRY`). Status words and dmesg units are other namespaces.

## Non-goals

- Full pub5 runtime parity by default
- Detectors for every principle
- Counting cargo size against the MASTER budget

## Growth rule

1. More true or usable constitution? 2. Smaller change? 3. Can it stay cargo? If (3), keep it out.

## Scope (constitution 1.3+)

No operator scope → narrowest safe scope (paths, then uncommitted, then constitutional core). Never whole monorepo by default. `/fix` is exhaustive within scope until plateau.

## Absolutes (do not dilute)

`PRESERVE_FIRST`, `TRUTHFUL_STATUS`, `ANTI_SIMULATION`, `REFUSE_RATHER_THAN_INVENT`, `NO_TRUNCATION`.
