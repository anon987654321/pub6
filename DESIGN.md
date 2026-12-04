# DESIGN — Why pub6 exists

## The problem with pub5

MASTER began as a single file (`master.json` / `master.yml`) that could be handed to an LLM. The model then *simulated* the whole system: identity, rules, refusal style, evidence discipline.

Over time the project optimized for a different goal: make every important property *externally true* even when the model, the process, or the disk are unreliable. That produced:

- Hash-chained ledgers with TOCTOU hardening
- 100+ KB lifecycle journals
- Large Law catalogues and detector graphs
- Visual evidence corpora
- Multi-pass convergence strategies
- ~3000 files

Each addition was locally reasonable. The end state was no longer something you could simply give to a model.

## The recovery

pub6 returns to the original insight:

> Clear constraints + a strong model are the source of power.

Enforcement machinery is useful but optional. The constitution is the product.

## What is constitutional vs optional vs cargo

**Constitutional (normative core)**

- `constitution.yml` — identity, absolute rules, method, principles of craft, status vocabulary, temperament, `/fix` practice
- `AGENTS.md` — short card derived from the constitution (must not contradict it)

**Optional machinery (runtime)**

- `lib/minimal_master.rb` — light checker against supplied evidence
- `lib/master/`, `bin/master` — agent loop, tools, receipts, detectors, `/fix`
- Hard budget: ≤ 3,000 lines, ≤ 25 files under `lib/`+`bin/`, no Gemfile (`test/test_budget.rb`)

**Product trees (cargo)**

- `RAILS/`, `OPENBSD/`, `STUDIO/`, `BIZ/` — ported workspaces that *consume* MASTER
- Not part of the runtime budget
- Not required for MASTER to exist or to be usable
- Findings and broken path references inside them are tracked as product work, not as constitutional failure of the core

If all optional machinery and all product trees are deleted, MASTER still exists: hand `constitution.yml` to a capable model.

## Non-goals

- Rebuilding the full pub5 runtime
- A comprehensive Law catalogue with detectors for every principle
- Guaranteeing properties under adversarial multi-writer disk conditions by default
- Counting product-tree size against the MASTER runtime budget
- Growing the runtime past its budget without an explicit, reviewed change to `test/test_budget.rb`

## Growth rule

New code or files must answer:

1. Does this make the constitution more true or more usable?
2. Is there a smaller change that achieves the same end?
3. Can this stay outside the constitution as optional machinery or product cargo?

If the answer to (3) is yes, keep it out of the normative core.

## Scope inference (constitution 1.1.0)

When the operator names no scope, the agent infers the narrowest safe scope, states it before acting, and keeps changes reversible. It refuses only when no safe scope can be inferred. `/fix` alone is therefore a complete request.
