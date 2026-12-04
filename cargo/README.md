# Cargo — product trees that consume MASTER

These trees are **not** part of the MASTER constitutional core or the runtime budget.
They live at the repo root for path familiarity (`RAILS/`, `OPENBSD/`, `STUDIO/`, `BIZ/`).
This directory holds shared cargo documentation only.

## Trees

| Tree | Role |
|------|------|
| `RAILS/` | Application suite (brgen, amber, …) |
| `OPENBSD/` | Host mirror, deploy, recovery (vm23) |
| `STUDIO/` | Creative tooling (dilla, lora, postpro, …) |
| `BIZ/` | Business plans and professional documents |

## Path migration (pub5 → pub6)

| pub5 path | pub6 path |
|-----------|-----------|
| `MASTER/data/soul.yml` | `constitution.yml` (identity + authority + temperament) |
| `MASTER/data/laws.yml` | `constitution.yml` (`absolute`, `method`, `principles`) |
| `MASTER/data/law/TREE_CONTRACTS.md` | Per-tree `CLAUDE.md` / future `CONTRACT.md` under each tree |
| `MASTER/AGENTS.md` | `AGENTS.md` (repo root) |
| `MASTER/bin/master` / `MASTER/bin/operator` | `bin/master` |
| `MASTER/bin/operator lint` | `bin/master check` |
| `MASTER/law/`, `MASTER/checks/` | `lib/master/laws/` (small detector set; not a full pub5 catalogue) |
| `MASTER/data/css_architecture.yml` | Prefer `RAILS/__shared/design/css_architecture.yml` when present |

There is **no** nested `MASTER/` directory in pub6. References to `MASTER/...` in cargo files are legacy and should be rewritten using the table above.

## Baseline (from PR #1 port @ pub5 7de1e77)

- Roughly **231 files** still mentioned `MASTER/` paths at port time.
- `bin/master check RAILS OPENBSD STUDIO BIZ` reported on the order of **2,147 findings** across ~5,167 files (demo credential-shaped strings, long methods, locale punctuation, large files, …).
- This baseline is a **work queue**, not a release gate for the MASTER core. Core gates remain: `rake` dogfood + unit tests + `test/test_budget.rb`.

## How to work a tree

```sh
# From repo root
bin/master check RAILS          # detectors only
bin/master fix RAILS/brgen      # scoped repair when a model is configured
```

Declare or accept an inferred scope; do not treat the whole monorepo as the default fix target.
