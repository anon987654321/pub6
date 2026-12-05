# OPENBSD — tree contract

This tree is **cargo**: it consumes MASTER; it is not part of the constitutional core or the runtime budget.

## Authority (pub6)

1. Repo-root [`constitution.yml`](../constitution.yml) — identity, absolute rules, method, principles, status vocabulary.
2. Repo-root [`AGENTS.md`](../AGENTS.md) — short operator card.
3. This file, [`OPENBSD/README.md`](README.md), and [`PATH_OWNERSHIP.yml`](PATH_OWNERSHIP.yml) — tree-local purpose and path risk.
4. [`OPENBSD/RUNBOOK.md`](RUNBOOK.md) — operator procedures; [`OPENBSD/data/operator.yml`](data/operator.yml) — recipes when present.

There is no nested `MASTER/` directory. Do not look for `MASTER/data/soul.yml`, `MASTER/data/laws.yml`, or `MASTER/data/law/TREE_CONTRACTS.md`.

## Runtime

- Entry: `bin/master` from the repository root.
- Host install / plan / verify: `OPENBSD/OPERATOR.sh` (see README).
- Deploy inventory remains generated from `RAILS/apps.yml` via tree-local scripts.

Path migration notes for the whole cargo set live in [`cargo/README.md`](../cargo/README.md).
