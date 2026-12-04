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

## What is constitutional vs optional

**Constitutional (this repo’s core)**

- `constitution.yml` — identity, absolute rules, method, status vocabulary, temperament
- `AGENTS.md` — short card derived from the constitution

**Optional machinery (present only if it earns its place)**

- `lib/minimal_master.rb` — light checker against supplied evidence
- Any future detectors, journals, ledgers, visual tools, product profiles

If all optional machinery is deleted, MASTER still exists and is usable: hand `constitution.yml` to a capable model.

The [playbook](PLAYBOOK.md) recovers selected methods and specialist knowledge
without importing their runtime implementations. The original pub5 sources remain
the detailed archive; recovery is not equivalent to feature parity.
[REFERENCE.yml](REFERENCE.yml) preserves the original statement and principle
map data outside the normative core. Its size is not a runtime or prompt cost
unless deliberately loaded. Application execution and visual verification remain
host capabilities, not properties of the receipt checker.

## Non-goals

- Rebuilding the full pub5 runtime
- A comprehensive Law catalogue inside the constitution
- Guaranteeing properties under adversarial multi-writer disk conditions by default
- Growing past a few dozen files without explicit justification against PRESERVE_FIRST, KISS, and YAGNI applied to the system itself

## Growth rule

New code or files must answer:

1. Does this make the constitution more true or more usable?
2. Is there a smaller change that achieves the same end?
3. Can this stay outside the constitution as optional machinery?

If the answer to (3) is yes, keep it out of the normative core.
