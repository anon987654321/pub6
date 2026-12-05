# Remaining `MASTER/` rewrite targets

Snapshot after the `cargo-path-references` entry-point pass. Not exhaustive
(private-repo code search is incomplete); prioritise by operator traffic.

## Done on this branch

- `cargo/README.md`, `cargo/REMAINING.md`
- `RAILS/CLAUDE.md`, `RAILS/PATHS.md`, **`RAILS/README.md`**
- `OPENBSD/CLAUDE.md`, `OPENBSD/README.md`
- `STUDIO/CLAUDE.md`, `STUDIO/PATHS.md`, **`STUDIO/README.md`**
- `BIZ/README.md`, `BIZ/PATHS.md`

## High priority next

| Area | Why |
|------|-----|
| `OPENBSD/RUNBOOK.md` | Long operator manual; likely many `MASTER/bin/operator` lines |
| `OPENBSD/OPERATOR.sh`, `OPENBSD/BOOTSTRAP.sh` | Executable paths |
| `BIZ/tools/bp_check.mjs` | May still shell out to `MASTER/bin/operator lint` |
| `RAILS/**/AGENTS.md`, engine READMEs | Per-app contracts |
| Shell helpers under `RAILS/_*.sh` | Deploy/runtime may embed `MASTER/` |

## Lower priority

- Historical prose that *describes* pub5’s MASTER layout (keep as history if labelled)
- Generated or vendored files
- Comments inside app code that only document old paths
- Deep LoRA/training prose that was condensed in `STUDIO/README.md` (behaviour remains in scripts under `lora/`)

## Suggested mechanical pass (local clone)

```sh
git grep -n 'MASTER/' -- RAILS OPENBSD STUDIO BIZ \
  | grep -v 'pub5/MASTER' \
  | grep -v 'PATHS.md' \
  | grep -v 'REMAINING.md' \
  > cargo/master-refs.txt
```

Rewrite using `cargo/README.md` tables; prefer `bin/master` and tree-local tools
over inventing a second operator binary.
