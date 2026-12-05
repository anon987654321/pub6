# STUDIO — pub6 path replacements

| Old (pub5) | New (pub6) |
|------------|------------|
| `MASTER/AGENTS.md` | [`AGENTS.md`](../AGENTS.md) |
| `MASTER/tools/…` (compat symlinks into STUDIO) | Call `STUDIO/` entrypoints directly (`replicate/bin/studio`, `lora/`, `dilla/`, `postpro/`) |
| `MASTER/bin/fix-here STUDIO …` | `bin/master fix STUDIO` (optional model) or `bin/master check STUDIO` |
| Nested `MASTER/` directory | Does not exist; constitutional core is repo-root `constitution.yml` |

Tree contract: [`CLAUDE.md`](CLAUDE.md).  
Shared cargo map: [`cargo/README.md`](../cargo/README.md).
