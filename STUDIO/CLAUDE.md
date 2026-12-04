# STUDIO — tree contract

This tree is **cargo**: it consumes MASTER; it is not part of the constitutional core or the runtime budget.

## Authority (pub6)

1. Repo-root [`constitution.yml`](../constitution.yml) — identity, absolute rules, method, principles, status vocabulary.
2. Repo-root [`AGENTS.md`](../AGENTS.md) — short operator card (editorial standard for technical prose).
3. This file and [`STUDIO/README.md`](README.md) — tree-local purpose and sharp edges.

There is no nested `MASTER/` directory. Do not look for `MASTER/AGENTS.md`, `MASTER/tools/`, or `MASTER/bin/fix-here`.

## Runtime

- Entry: `bin/master` from the repository root.
- Checks: `bin/master check STUDIO` (or a narrower path).
- Repair: `bin/master fix STUDIO` when a model is configured (replaces the old `MASTER/bin/fix-here STUDIO` path).
- Tooling ownership stays under `STUDIO/` (`dilla/`, `lora/`, `postpro/`, `replicate/`).

Path migration notes: [`cargo/README.md`](../cargo/README.md).
