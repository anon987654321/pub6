# RAILS — pub6 path replacements

Until every mention of `MASTER/` inside this tree is rewritten, use this table.
Full migration map: [`cargo/README.md`](../cargo/README.md).

| Old (pub5) | New (pub6) |
|------------|------------|
| `MASTER/AGENTS.md` | [`AGENTS.md`](../AGENTS.md) |
| `MASTER/data/soul.yml` / `laws.yml` | [`constitution.yml`](../constitution.yml) |
| `MASTER/bin/operator …` | `bin/master …` (subset of commands; not a full operator surface yet) |
| `MASTER/bin/operator test RAILS/…` | App-local `bin/ci` / `bin/rails test`, or `bin/master check RAILS/…` |
| `MASTER/bin/operator premerge` | Not ported; use app `bin/ci` and `bin/master check RAILS` |
| `MASTER/bin/operator cities` | Read `apps.yml` directly |
| `MASTER/checks/runner.rb` | `bin/master check` + tree tests |
| `MASTER/tools/rails` | Not ported as a tree; prefer app scripts under `RAILS/` |
| `MASTER/tools/visual/…` | Not ported; visual evidence stays app/local until reintroduced |
| `MASTER/contracts/studio.rb` | STUDIO owns media tools; call `STUDIO/` entrypoints |
| `MASTER/web` / `…/MASTER/web` | No in-tree MASTER web app in pub6 core; treat as absent unless reintroduced under cargo |
| `MASTER/data/operator_seams.yml` | Operator-only work: track in tree README or issues, not a missing MASTER file |
| `/fix RAILS` | `bin/master fix RAILS` (or narrower path) |

Tree contract: [`CLAUDE.md`](CLAUDE.md).
