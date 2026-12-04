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

## What is core vs cargo

| Layer | Paths | Budget / status |
|-------|--------|-----------------|
| **Constitutional core** | `constitution.yml`, `AGENTS.md` | Normative; < 600 lines target |
| **Optional runtime** | `bin/master`, `lib/master/`, `lib/minimal_master.rb`, `test/` | ≤ 3,000 lines, ≤ 25 files, no gems (`test/test_budget.rb`) |
| **Product trees (cargo)** | `RAILS/`, `OPENBSD/`, `STUDIO/`, `BIZ/` | Ported from pub5; consume MASTER; **not** part of the runtime budget |

The product trees are workspaces that use MASTER. They are not MASTER. Deleting them leaves a complete, usable constitutional agent.

### Known baseline on ported trees (do not treat as a surprise)

After port from pub5 @ 7de1e77:

- ~231 files still refer to old `MASTER/` paths that no longer exist.
- `bin/master check RAILS OPENBSD STUDIO BIZ` reports on the order of **2,147 findings** across ~5,167 files (demo credential-shaped strings, long methods, locale punctuation, large files, etc.).
- These findings are a **recorded baseline** for follow-up work, not a claim that the trees are constitutionalized.

## Layout

```
constitution.yml       # Highest authority — the entire normative core
AGENTS.md              # Short operator / agent card derived from the constitution
README.md              # This file
DESIGN.md              # Why pub6 exists; growth rules
bin/master             # Runtime entrypoint (optional)
lib/master/            # Runtime: agent loop, tools, receipts, detectors, /fix
lib/minimal_master.rb  # Claim checker; the runtime's verdict delegates to it
test/                  # Tests, plus bad/good fixtures for every detector
Rakefile               # rake: dogfood (MASTER checks itself) then tests
RAILS/ OPENBSD/ STUDIO/ BIZ/   # Product trees (cargo) ported from pub5
```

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

`MASTER_MODEL=provider:model` picks the model: anthropic, openai, openrouter,
xai, deepseek, zai, gemini, ollama or gateway (`MASTER_GATEWAY_URL`). With
`ANTHROPIC_API_KEY` set and no `MASTER_MODEL`, it uses `anthropic:claude-opus-5-5`.
Without a model, `fix` lists findings and changes nothing.

What the runtime enforces in code, and nothing more:

- PASS stands only if receipts show an observation, and a passing check after the last change.
- Writes stay inside the project, never touch `constitution.yml` or `.git/`, and keep file modes.
- Destructive commands are refused; anything beyond read-only and test commands needs approval (`MASTER_YES=1` approves).
- `/fix` changes only files git can restore, and names what it refuses or leaves unreviewed.
- The runtime stays within 3,000 lines and 25 files (`test/test_budget.rb`).

## Relationship to pub5

pub5 became a large constitutional *runtime* (3000+ files). pub6 returns to the original insight: clear constraints + a strong model are the source of power. Enforcement machinery is demoted to optional implementation. Product trees may still be large; that size belongs to the products, not to MASTER.

## Status vocabulary

`PASS` · `FAIL` · `INCONCLUSIVE` · `REFUSED`

These four values are closed. No other status words are used for claims about work done.
