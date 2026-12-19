# STUDIO /fix — fourth pass, the delta on `0a4fd1f9`

Head under review: `0a4fd1f9`, after `983b31ea` closed the law findings this lane had also been repairing. Lane: Debian sandbox, off-host. Ruby 3.3.14, ffmpeg 7.1.6, ruby-vips 2.3.0, sass-embedded 2.2.0, node 24.22.3.

Two lanes worked the same trees at the same time. This lane's repairs to the map contract, the hook projections, OPENBSD strict mode, the eight release pins and six over-threshold methods were dropped on rebase because `983b31ea` carries equivalents; what follows is only what this lane found that the tree still had wrong, and each item is measured.

## Measurement on `0a4fd1f9`

```text
check MASTER:  PASS, 0 findings; 242 measured
check RAILS:   PASS, 0 findings; 3894 measured
check OPENBSD: PASS, 0 findings; 73 measured
check BIZ:     PASS, 0 findings; 12 measured
check STUDIO:  PASS, 0 findings; 257 measured
suite dilla:   192 runs, 47672 assertions, 6 failures, 2 errors, 1 skip
```

Law-clean and still wrong in three places, which is the case the law set is meant to leave to a reader.

## Findings and repairs

1. `STUDIO/dilla/lib/fx_emulation.rb` — three terms described as shelves were written `equalizer ... t=h:w=…`. `equalizer` is a peaking filter and `w` there is hertz, so `gml_matte` was a 0.5 Hz spike at 11 kHz, `dub_darken` a 0.7 Hz one at 6 kHz, and `pultec_air`'s top band a 0.6 Hz one. Measured on pink noise, `equalizer=f=11000:t=h:w=0.5:g=2.0` moves the signal by -64.3 dB and `highshelf=f=11000:t=o:w=1:g=2.0` by -21.3 dB, against a -60 dB null floor. The engine agreed without being asked: the colour sweep reported `outboard:gml_matte: transparent`, and `TestMeasure#test_verify_runs_core_checks_without_dilla` was red in the full suite and green alone, because the sweep only runs when dilla.rb has populated the stage list. All three are `highshelf ... t=o:w=1` now; the sweep passes and that test is green in the suite. `dub_darken`'s measurement table was taken with its shelf inert and now says so, and its old note that "the shelf is still doing something audible on the echo tails" is replaced by the fact that it was not.
2. `STUDIO/dilla/dilla.rb:418` — `apply_subcommand` dispatched `fx-selftest` to `fx_self_test`, which the module does not define; the documented subcommand died with `NoMethodError` before doing anything. It now calls `apply_fx_selftest` and reports `all 7 stages verified`.
3. `STUDIO/dilla/lib/soundfont.rb` — `patch_sf2_path` returned the cache path for a voice-specific bank whether or not the file was there, so `patch_for("rhodes_mark1")` handed fluidsynth `galaxy-electric-pianos.sf2` on a host that had never fetched it. fluidsynth then renders silence, and the module's own fallback to the pad bank never ran. It falls back now. This only became visible once the lane had a bank to fall back *to*; before that `pad_soundfont_path` was nil and the two tests were red for that reason instead.
4. `STUDIO/dilla/test/dilla_test.rb:317` — the wizard-default contract called `Dilla.default_render_directory`, which `fb544fce` renamed to `default_out_dir`; the test asserted a refusal path through a method that no longer existed, so it failed with `NoMethodError` instead of the `UsageError` it is about. The test follows the method the wizard actually calls (`dilla.rb:877`).

## Measurement after the delta

```text
check MASTER:  PASS, 0 findings; 242 measured
check RAILS:   PASS, 0 findings; 3894 measured
check OPENBSD: PASS, 0 findings; 73 measured
check BIZ:     PASS, 0 findings; 12 measured
check STUDIO:  PASS, 0 findings; 257 measured
suite dilla:   192 runs, 47690 assertions, 4 failures, 2 errors, 1 skip
fx selftest:   all 7 stages verified
```

The six remaining reds were all `TestSoundFont`, because this lane had no fluidsynth and no bank. Provisioning it (`apt-get install fluidsynth fluid-soundfont-gm`, then `DILLA_SOUNDFONT=/usr/share/sounds/sf2/FluidR3_GM.sf2`) turned that guess into a measurement, and the measurement found item 3:

```text
suite dilla, bank provisioned: 192 runs, 47699 assertions, 0 failures, 0 errors, 1 skip
suite dilla, no bank:          9 soundfont tests: 1 failure, 2 errors
```

Without a bank the three reds are the provisioning signal the tests are written to give; with one, the suite is clean.

Verdict: five of five trees PASS, and the dilla suite passes end to end on a lane with fluidsynth and a General MIDI bank.
