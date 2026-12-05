# Cargo — product trees that consume MASTER

These trees are **not** part of the MASTER constitutional core or the runtime budget.
They live at the repo root for path familiarity (`RAILS/`, `OPENBSD/`, `STUDIO/`, `BIZ/`).
This directory holds shared cargo documentation only.

## Trees

| Tree | Role | Contract | Path cheat-sheet |
|------|------|----------|------------------|
| `RAILS/` | Application suite (brgen, amber, …) | [`RAILS/CLAUDE.md`](../../RAILS/CLAUDE.md) | [`RAILS/PATHS.md`](../../RAILS/PATHS.md) |
| `OPENBSD/` | Host mirror, deploy, recovery (vm23) | [`OPENBSD/CLAUDE.md`](../../OPENBSD/CLAUDE.md) | (see CLAUDE + README) |
| `STUDIO/` | Creative tooling (dilla, lora, postpro, …) | [`STUDIO/CLAUDE.md`](../../STUDIO/CLAUDE.md) | [`STUDIO/PATHS.md`](../../STUDIO/PATHS.md) |
| `BIZ/` | Business plans and professional documents | (README + PATHS) | [`BIZ/PATHS.md`](../../BIZ/PATHS.md) |

## Path migration (pub5 → pub6)

| pub5 path | pub6 path |
|-----------|-----------|
| `MASTER/data/soul.yml` | `MASTER/constitution.yml` (identity + authority + temperament) |
| `MASTER/data/laws.yml` | `MASTER/constitution.yml` (`absolute`, `method`, `principles`) |
| `MASTER/data/law/TREE_CONTRACTS.md` | Per-tree `CLAUDE.md` under each tree |
| `MASTER/AGENTS.md` | `MASTER/AGENTS.md` |
| `MASTER/bin/master` / `MASTER/bin/operator` | `MASTER/bin/master` (subset of operator surface; see per-tree PATHS.md) |
| `MASTER/bin/operator lint` | `MASTER/bin/master check` |
| `MASTER/bin/fix-here` | `MASTER/bin/master fix` |
| `MASTER/law/`, `MASTER/checks/` | `lib/master/laws/` (small detector set; not a full pub5 catalogue) |
| `MASTER/data/css_architecture.yml` | Prefer `RAILS/__shared/design/css_architecture.yml` when present |
| `MASTER/tools/…` | Tree-local tools (`STUDIO/…`, `RAILS/…`, `OPENBSD/bin/…`) |

MASTER/ is restored at the repository root. This table records the prior cargo port; references must now be reconciled against the actual MASTER/ layout, not mechanically rewritten to obsolete root-level paths.

## What this branch already rewrote

- Entry contracts: `RAILS/CLAUDE.md`, `OPENBSD/CLAUDE.md`, `STUDIO/CLAUDE.md`
- Narrative READMEs: `BIZ/README.md`, `OPENBSD/README.md` (deploy/operator lines)
- Cheat-sheets: `RAILS/PATHS.md`, `STUDIO/PATHS.md`, `BIZ/PATHS.md`

**Still legacy:** deep links inside `RAILS/README.md`, `STUDIO/README.md`, `OPENBSD/RUNBOOK.md`, shell/Ruby tools that invoke `MASTER/bin/operator`, and similar. Treat PATHS.md as authoritative until those files are edited.

## Baseline (from PR #1 port @ pub5 7de1e77)

- Roughly **231 files** still mentioned `MASTER/` paths at port time.
- `MASTER/bin/master check RAILS OPENBSD STUDIO BIZ` reported on the order of **2,147 findings** across ~5,167 files (demo credential-shaped strings, long methods, locale punctuation, large files, …).
- This baseline is a **work queue**, not a release gate for the MASTER core. Core gates remain: `rake` dogfood + unit tests + `test/test_budget.rb`.

## How to work a tree

```sh
# From repo root
MASTER/bin/master check RAILS          # detectors only
MASTER/bin/master fix RAILS/brgen      # scoped repair when a model is configured
```

Declare or accept an inferred scope; do not treat the whole monorepo as the default fix target.
