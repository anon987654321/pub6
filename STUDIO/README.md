# STUDIO

Music, image and film tools. Local source; private sources and working
renders stay off-repo.

| Owner | Path |
|-------|------|
| Beat engine + RG-69 | `dilla/` |
| Photography + consent | `selfie/` |
| Finish / grade | `postpro/` |
| Shared CLI + models | `repligen/` |

```sh
ruby STUDIO/repligen/bin/studio
```

Final named stills and promo cuts are `SELFIE_*` and `PROMO_*`; raw and graded
intermediates remain local. `selfie.rb` runs the configured editorial review gate
and writes a receipt; `rake -f STUDIO/repligen/Rakefile review` reruns it over
delivered assets. Details live next to the code
(`dilla/README.md`, `selfie/README.md`, `postpro/README.md`, `repligen/README.md`).
