# CORE

| Path | Role |
|------|------|
| `constitution.yml` | Absolutes, method, principles |
| `laws.yml` or `REFERENCE.yml` | Law corpus |
| `lib/` `bin/` | Optional runtime |
| `test/` | Behaviour and boundaries |
| `data/tokens.yml` | Shared design values recovered from pub5; product palettes retained |
| `tools/design_tokens.rb` | Generate and verify inherited Rails token projections |
| `tools/rails/build_all_css.rb` | Build and check application stylesheets on development hosts |
| `contracts/` | Stable cross-tree interfaces for Rails consumers; no product implementation |

Not MASTER: `RAILS/` `OPENBSD/` `STUDIO/` `BIZ/` at repo root.

```sh
git mv MASTER/REFERENCE.yml MASTER/laws.yml   # when ready
```
