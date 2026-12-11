# STUDIO

Make something worth keeping.

Make music, photographs and films. Keep private sources and working renders
outside the repository.

[dilla](dilla/README.md) makes beats and runs RG-69.
[selfie](selfie/README.md) makes photographs with consent.
[postpro](postpro/README.md) develops images.
[repligen](repligen/README.md) shares the command line and models.

```zsh
ruby STUDIO/repligen/bin/studio
```

Final named stills and promo cuts are `SELFIE_*` and `PROMO_*`; raw and graded
intermediates remain local. `selfie.rb` runs the configured editorial review gate
and writes a receipt; `rake -f STUDIO/repligen/Rakefile review` reruns it over
delivered assets. Gallery interaction and accessibility checks live in
`selfie/test/selfies_gallery_test.rb`; rendering alone is not acceptance.
