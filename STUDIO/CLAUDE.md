# STUDIO — tree contract

This tree is **cargo**: it consumes MASTER; it is not part of the constitutional core or the runtime budget.

Authority order and editorial standard belong to the repository, not to this
tree: [`constitution.yml`](../constitution.yml) and [`AGENTS.md`](../AGENTS.md).
This file owns the tree's purpose and sharp edges; [`README.md`](README.md) owns
the tool map.

There is no nested `MASTER/` directory. Do not look for `MASTER/AGENTS.md`, `MASTER/tools/`, or `MASTER/bin/fix-here`.

## Runtime

- Entry: `bin/master` from the repository root.
- Checks: `bin/master check STUDIO` (or a narrower path).
- Repair: `bin/master fix STUDIO` when a model is configured (replaces the old `MASTER/bin/fix-here STUDIO` path).
- Tooling ownership stays under `STUDIO/` (`dilla/`, `lora/`, `postpro/`, `replicate/`).

Path migration notes: [`PATHS.md`](PATHS.md).
