# STUDIO

Make something worth keeping.

Music, photography and film. Keep private sources and working renders
outside Git. Judge improvements by actual listening, viewing and delivery
quality; keep experimental features out of the launch critical path.

[dilla](dilla/README.md): beats and TRYM3000.
[selfie](selfie/README.md): photographs with consent.
[postpro](postpro/README.md): image development.
[repligen](repligen/README.md): shared CLI and models.

```zsh
ruby STUDIO/repligen/bin/studio
```

Name final stills `SELFIE_*` and promo cuts `PROMO_*`; keep raw and graded
intermediates local. `selfie.rb` runs editorial review and records a receipt.
Rerun over delivered assets with `rake -f STUDIO/repligen/Rakefile review`.
Test gallery interaction and accessibility in
`selfie/test/selfies_gallery_test.rb`. Rendering alone is not acceptance.

[Backlog](TODO.md)
