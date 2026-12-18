# Comfort and production backlog

Companion to the 110 proposals. Status is per commit, not per intention: an item is `landed` only when its behaviour is covered by a test or a measurement in this file.

Legend: `landed` = in the tree with evidence. `queued` = proposed, not written. `blocked` = conflicts with an existing contract test.

## Master, dynamics, tone

| # | Item | Status |
|---|---|---|
| 1 | True-peak limiter in the master chain | landed |
| 2 | LUFS target instead of peak normalise | queued — `steer_to_reference!` already steers the general chain; the concrete and techno chains do not call it |
| 3 | K-weighting in `gate_loudness` | queued |
| 4 | 4x oversampled limiting | queued — needs an interpolator before `limit!` |
| 5 | dBTP ceiling and PLR readout | partial — `Master.peak_db` reports the sample peak and the limiter test asserts the ceiling; a band-limited inter-sample meter is queued |
| 6 | High-shelf easing at 8-10 kHz | queued — `air!` owns the shelf; a second shelf needs its own owner |
| 7 | Dynamic resonance suppression | queued — needs an STFT |
| 8 | Frequency-dependent `width!` | landed as `mono_below:` (default 0 keeps the old contract) |
| 9 | Mono-sum below 110 Hz | landed — chains pass `mono_below: 110` |
| 10 | Multiband glue | queued |
| 11 | Program-dependent release | queued |
| 12 | Transient designer | queued |
| 13 | Filtered sidechain key | already true — the key is kick events, not full band |
| 14 | Multiband ducking | queued |
| 15 | Musical release time | landed — derived from BPM at the call site |
| 16 | Phase-align layered kick | queued |
| 17 | Velocity-to-brightness | queued |
| 18 | Round-robin drum variants | queued |
| 19 | Soft clipper before the limiter | landed — `saturate!` with a knee is that stage; the chains now run it before `limit!` |
| 20 | Keyed high shelf on cymbals | queued |
| 21 | DC block on reverb sends | queued |
| 22 | Comfort macro | queued |

## Groove and time

| # | Item | Status |
|---|---|---|
| 23 | Learned micro-timing | queued |
| 24 | Clock drift | queued |
| 25 | Late snare, early hat | queued |
| 26 | Swing depth per subdivision | queued — `swing_by_lane` covers lanes, not subdivisions |
| 27 | Shaped ghost-note velocity | queued |
| 28 | Pad release humanisation | queued |
| 29 | Accent hierarchy | queued |
| 30 | Bar-boundary fills | queued |
| 31 | Bass turnarounds | queued |
| 32 | Seeded bar mutation | queued |
| 33 | Scheduled silence | queued |
| 34 | Groove import from MIDI | queued |
| 35 | Probability, ratchet, flam in Ruby | queued |
| 36 | Tempo-relative reverb decay | queued |
| 37 | Density arc for percussion | queued |
| 38 | Tempo map | queued |

## Space

| # | Item | Status |
|---|---|---|
| 39 | Freeverb 8 combs and 4 allpasses | landed |
| 40 | Damping in comb feedback | landed |
| 41 | Modulated comb lengths | queued — index-based buffers need a fractional read |
| 42 | Early reflections | landed — four taps at 7/11/17/23 ms ahead of the tail |
| 43 | Two sends, room and plate | queued |
| 44 | Ducked reverb return | queued |
| 45 | High-pass the return | queued |
| 46 | Pre-delay | queued |
| 47 | Filtered ping-pong delay | queued — `apply_delay` filters one way only |
| 48 | Musical delay time | queued |
| 49 | Modulated delay | queued |
| 50 | Haas cap | queued |
| 51 | Mid/side transient shaping | queued |
| 52 | Stereo correlation check | queued |
| 53 | Room tone bed | queued |
| 54 | Depth by send | queued |

## Texture and noise

| # | Item | Status |
|---|---|---|
| 55 | Tape hysteresis | queued |
| 56 | Transformer nonlinearity | queued |
| 57 | TPDF dither on the 16-bit write | landed — silence stays silent |
| 58 | Band-limit before `crush!` | queued |
| 59 | RIAA-shaped crackle, rig value wired | landed |
| 60 | Crackle behind the music (band-limited) | landed |
| 61 | Dropouts on phrase boundaries | queued |
| 62 | Hiss automated to density | queued |
| 63 | Duck the vinyl bed | queued |
| 64 | Per-bar vinyl drift | queued |
| 65 | Denormal guards | queued |
| 66 | Render the tail past the last note | partial — fades are now raised-cosine and skipped when the tail is already silent; extending the buffer past the last note is still owned by the planner |

## Offline Ruby, modern practice

| # | Item | Status |
|---|---|---|
| 67 | Spectral dynamics | queued |
| 68 | Adaptive EQ against `measured_canon` | queued |
| 69 | Upward compression | queued |
| 70 | Exciter above 2 kHz | queued |
| 71 | Mid/side compression | queued |
| 72 | Spectral gate on the send | queued |
| 73 | Loudness-matched A/B | queued |
| 74 | Perceptual drift test | queued |
| 75 | 24-bit and float output | queued |
| 76 | Polyphase resampling | queued |
| 77 | Stem export | queued |
| 78 | Deterministic render test | landed for `limit!` and dither |
| 79 | Seed-driven moods | queued |
| 80 | Section-aware mastering | queued |
| 81 | Spectral centroid arc | queued |
| 82 | Click and pop detection | queued |
| 83 | DC offset assertion | already covered by the existing loudness test |
| 84 | Headroom assertion | landed — the limiter test asserts the ceiling |
| 85 | Reverb tail decay assertion | landed |
| 86 | CPU budget test | landed for the reverb rebuild |
| 87 | One-pole audit | queued |
| 88 | True-peak soft clip calibration | queued |

## Browser engine

| # | Item | Status |
|---|---|---|
| 89 | A real limiter | withdrawn — the live master already limits through `finalDynamics` and the `ceiling` shaper; the variable named `limiter` is a pass-through gain, so replacing it would double-limit. Rename queued |
| 90 | Master chain order | queued |
| 91 | Convolver from a generated impulse | queued |
| 92 | Oversampled drum drive | landed |
| 93 | Sidechain duck on pads | queued |
| 94 | LUFS meter | queued |
| 95 | Peak hold and clip indicator | queued |
| 96 | Per-lane swing and offset UI | queued |
| 97 | Probability and ratchet in Ruby | queued |
| 98 | Velocity-to-filter | queued |
| 99 | Tape stop and filter sweep | queued |
| 100 | Latency-compensated scheduling | queued |
| 101 | A/B with loudness matching | queued |
| 102 | Stem render via OfflineAudioContext | queued |
| 103 | Reuse analysers | queued |
| 104 | Deterministic seeding check | queued |
| 105 | Mono-compatibility button | queued |
| 106 | Comfort macro in the UI | queued |
| 107 | Reverb damping control | queued |
| 108 | Tempo-relative compressor release | already present, undocumented |
| 109 | Single capability probe for FX | queued |
| 110 | Per-lane dB readout | queued |

## Blocked or withdrawn

- 8 as originally written (unconditional frequency-dependent width) would break `test_mid_side_width_preserves_mid_and_increases_side`, which pins the DC behaviour of `width!`. Landed instead as an opt-in keyword.
- 91 with `Tone.Freeverb` or `Tone.JCReverb` is forbidden by `test_trym_does_not_construct_tone_audio_worklet_reverbs`: those nodes build AudioWorklets that fail on `blob:null` origins. A `Convolver` is allowed.
