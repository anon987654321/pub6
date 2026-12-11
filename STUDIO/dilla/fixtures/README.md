# Fixtures

Make the sample before you flip it.

`royal_garden_seed11.wav` — the rights-cleared sample source for the
j_dilla production profile's chopped-record layer (`sample_loop`).

Provenance: rendered in-repo, no external material:

    ruby dilla.rb --out <dir> --seed 11 --progression royal_garden --bars 8

then downmixed to mono 16-bit 44.1 kHz with ffmpeg. Rights are clear by
construction: the record is this engine's own output, generated from
authored data. The chop plan (chroma-matched slices, SP-12-style 6.2 kHz
low-pass and 12-bit crush) lives in `SampleFlip` inside `dilla.rb`; the
per-render report lands in `session.json` under `sample_flip`. Provenance
reports `sample_rights_status: operator_attestation_required` for every
render that uses it — the attestation is the operator's, not the
engine's.
