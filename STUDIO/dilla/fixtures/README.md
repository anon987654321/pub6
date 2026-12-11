# Fixtures

Make the sample before you flip it.

`royal_garden_seed11.wav` supplies the `j_dilla` profile's chopped-record
layer (`sample_loop`). It contains only the engine's own authored material:

    ruby dilla.rb --out <dir> --seed 11 --progression royal_garden --bars 8

Downmix with ffmpeg to mono, 16-bit, 44.1 kHz. The `SampleFlip` class in
`dilla.rb` owns chroma-matched chops, SP-12-style 6.2 kHz low-pass and
12-bit crush. Each render records its chop plan in `session.json` under
`sample_flip`.

The source is rights-cleared by construction. Renders still report
`sample_rights_status: operator_attestation_required`: the operator,
not the engine, attests rights.
