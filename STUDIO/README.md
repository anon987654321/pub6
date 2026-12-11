# STUDIO

Make something worth keeping.

Make music, photographs and films. Keep private sources and working renders
outside Git.

[dilla](dilla/README.md): beats and RG-69.
[selfie](selfie/README.md): photographs with consent.
[postpro](postpro/README.md): image development.
[repligen](repligen/README.md): shared CLI and models.

```zsh
ruby STUDIO/repligen/bin/studio
```

Name final stills `SELFIE_*` and promo cuts `PROMO_*`; keep raw and graded
intermediates local. `selfie.rb` runs editorial review and records a receipt.
Rerun over delivered assets with `rake -f STUDIO/repligen/Rakefile review`. Gallery interaction and accessibility checks live in
`selfie/test/selfies_gallery_test.rb`; rendering alone is not acceptance.
