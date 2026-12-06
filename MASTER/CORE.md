# CORE

| Path | Role |
|------|------|
| `constitution.yml` | Absolutes, method, principles |
| `laws.yml` or `REFERENCE.yml` | Law corpus |
| `lib/` `bin/` | Optional runtime |
| `Rakefile` | Tasks: `rake test`, `rake dogfood` |
| `test/` | Budget + behaviour |
| `web/` | Face preview, standalone |

Not MASTER: the product trees at repo root (`RAILS/` `OPENBSD/` `STUDIO/`
`BIZ/`), plus root-level tooling and docs.

```sh
git mv MASTER/REFERENCE.yml MASTER/laws.yml   # when ready
```
