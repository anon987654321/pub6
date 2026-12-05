# MASTER core

Map of the constitutional product. Orientation only — not normative.

## In scope

| Path | Role |
|------|------|
| `constitution.yml` | Absolutes, method, status, principle index |
| `REFERENCE.yml` | Law corpus (full statements); co-governs craft |
| `lib/minimal_master.rb` | Optional claim checker |
| `lib/master.rb` + `lib/master/*` | Optional runtime |
| `bin/master` | Runtime entry; `prompt` prints constitution + law corpus |
| `test/test_budget.rb` | ≤ 3 000 lines, ≤ 25 files under `lib/`+`bin/`, no Gemfile |
| `test/*` | Behaviour of the above |

## Out of scope

`RAILS/`, `OPENBSD/`, `STUDIO/`, `BIZ/` — product cargo, not MASTER runtime budget.

## Modes

1. **Pure prompt** — `constitution.yml` + law corpus (`REFERENCE.yml`)  
2. **Light enforcement** — + `minimal_master.rb`  
3. **Runtime** — + `bin/master`

Normative text has one owner chain: constitution absolutes, then law corpus. AGENTS/CORE/TREE/README do not add rules.
