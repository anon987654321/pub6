# MASTER core

This file is the map of the **constitutional product**. Everything else is optional machinery or cargo.

## In scope (this is MASTER)

| Path | Role |
|------|------|
| `constitution.yml` | Highest authority. System prompt is this file verbatim. |
| `AGENTS.md` | Short operator card. Must not contradict the constitution. |
| `lib/minimal_master.rb` | Light claim checker (optional). |
| `lib/master.rb` + `lib/master/*` | Optional runtime: agent, tools, receipts, verdict, detectors, `/fix`. |
| `bin/master` | Runtime entry. |
| `test/test_budget.rb` | Hard growth limit (≤ 3 000 lines, ≤ 25 files under `lib/`+`bin/`, no Gemfile). |
| `test/*` (core) | Constitution, budget, detectors, runtime behaviour. |
| `README.md`, `DESIGN.md`, this file | Orientation only; not normative. |

## Out of scope (not MASTER)

| Path | Role |
|------|------|
| `RAILS/`, `OPENBSD/`, `STUDIO/`, `BIZ/` | Product trees. Consume MASTER. Not in the runtime budget. |
| `cargo/` | Cargo documentation only. |

Deleting every out-of-scope path leaves a complete MASTER: hand `constitution.yml` to a model, or run `bin/master` on the remaining tree.

## Modes

1. **Pure prompt** — `constitution.yml` only  
2. **Light enforcement** — + `lib/minimal_master.rb`  
3. **Runtime** — + `bin/master` and `lib/master/`  

## Growth rule

New core code answers: (1) more true or usable constitution? (2) smaller change? (3) can it stay cargo? If (3) is yes, keep it out.
