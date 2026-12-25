# dilla — the STUDIO beat engine

> **Engine.** `dilla.html` is the only music engine. The Ruby engine (`dilla.rb` and its
> libraries) was removed on 2026-12-25 because it made worse music than the page. Sections
> below that name `dilla.rb` or its flags describe the retired engine and stay as history
> until they are rewritten. `lib/analog_synth.rb` remains because `photo/postpro` shares it.


A beat is more than notes on a grid.

Explore rhythm, harmony and the character of old recording equipment.
Give notes a human pocket and sound a tactile edge. Start with a showcase,
choose a groove, change the harmony or make your own track.
A generated study is not an original artist recording.

The synth and Ableton recovery tools use Ruby's standard library; no gems
or hosted services required. `dilla.rb` renders at 44.1 kHz: 96 PPQN MPC feel, 53–56% swing pocket,
snares early / kicks late / hats forward, jazz voicings that voice-lead,
12-bit drum grit, a 40 Hz sub gated by the kick, vinyl dust and dub throws
over the top. The recovered chord transcriptions (Fantastic Vol 2, Donuts,
The Shining) play as first-class progressions beside the engine's own.

## v4.7 Dilla-time pockets

`data/music.yml` (grooves) is the shared per-lane source for both engines. Each
pocket carries an independent `nudge`, `swing_by_lane` and
`quantize_strength`; `dilla_classic` is the reference pocket (snare early,
hats near the grid, kick slightly late). Ruby applies soft quantize in the
sequencer and injects ghost notes for pockets that ask for them; the browser
applies the same values in `DILLA_GROOVES`, `DILLA_LANE_SWING`,
`DILLA_LANE_Q` and `softQuantizeSeconds`. The `degrade` flag runs the
non-club master through a 12-bit / 9 kHz path.

```sh
ruby STUDIO/dilla/dilla.rb --style j_dilla --profile dilla_classic --out /tmp/dilla-classic
```


TRYM3000 uses carbon, concrete and restrained olive, with a paper light theme.
Controls are tactile, labels legible and playback states explicit. The visual
language does not change the groove, mix or synth engine.

## TRYM3000 club session

Concrete Motif introduces an original F-minor motif and bass in the first beat, with an eight-bar melodic trajectory, resonant FM and a 15-step hat cycle. Concrete keeps its own pedal and stabs. Generate respects lane locks and varies the motif and bass within the key. The Ruby companion uses the same musical principles with a separate native DSP engine:

```sh
ruby STUDIO/dilla/dilla.rb concrete --out /tmp/concrete --seed 42 --bars 16
```

Use `--bars 128` for the full arrangement.

Fresh sessions open with Concrete: 138 BPM, F-minor pedal, a dedicated synthesized club kick and percussion,
resonant analogue stabs, sparse Juno-inspired air and a 128-bar
arrangement (3:43 before the tail). The bass and stabs enter in the first bar;
pads enter in bar five. The default seed is fixed; Generate chooses a new seed.
Performance macros coordinate existing controls: Tension, Movement, Space and
Density. Closed hats choke open hats. Explicit hits survive density changes.
Scene Launch jumps to the selected section on the next scheduled bar. Capture
scenes records the selected start and quantized jumps into the session; WAV
and MIDI follow that scene order, then continue to the end. Capture is bounded
to 128 bars and rejects incompatible or oversized jumps. It captures scene
order, not live tempo, mixer, patch or parameter automation. Clear capture
restores ordinary arrangement export.
Patch selectors group instrument families and retain favorites locally.
Club keys support per-step cutoff locks through the existing step menu. Acid Circuit and Dub Chamber offer
two different starting points. Song, loop, save, MIDI and WAV use the
same arrangement; saved sessions still restore their own settings.
Generate favours the selected genre; it does not add new random effects
to techno. The Techno button selects Concrete.

Club synthesis now uses one pitch-swept kick, a kick-fed filtered rumble,
short bass notes, resonant stab/acid voices and dedicated clean drum/bass
routing. Sound exposes kick tune, decay, rumble, synth cutoff and resonance.
These are synthesized approximations, not measured hardware emulations.
The club engine now uses independent metallic percussion envelopes, a short
bass voice, monophonic resonant acid with accent/glide, deterministic phrase
movement and restrained mutations. Explicit step overrides take precedence.
Rumble has independent tuning and decay; dub send and feedback are separate.
Generate adds seeded rhythmic and harmonic variants without changing locked lanes.
Concrete develops an F-minor motif through seven-step replies, independent pad
movement and a distinct second drop. Density adds percussion and harmonic
responses above its midpoint while retaining kick and bass. Explicit disabled
steps, notes and cutoff locks take precedence in every pitch-routing mode.
Export metrics also report stereo correlation, mono fold-down, low-frequency
side/mid ratio and approximate mono spectral shares (120/500/2000/8000 Hz bands).
Compare A/B swaps the current and previous generated takes.
Style and mood changes respect locked instrument patterns, patches and levels.
The patch selector surfaces a small curated starting set without removing the
catalogue. Zero-wet room and HRTF feeds disconnect. Next: broader per-lane
timbre locks, parameter automation and deeper DJ transition macros.

Study [ringtone.tools](https://www.ringtone.tools/) for independent rhythm
and pitch (MIDI Bag), terrain oscillators (wav_Map), multi-model synthesis
(P_4L II), parallel sample playback (Copy Machine), morphing modulation
(ringtone LFO), and distributed note routing (Hocket II). Extend the existing
native implementations rather than import Max patches or duplicate controls.
Use deterministic, bounded modulation in live and offline rendering.
Do not claim hardware fidelity without listening and measurement.

## Render

```sh
ruby dilla.rb                          # original showcase: F-minor Dub Study
ruby dilla.rb --list                   # progressions, drum patterns, groove profiles
ruby dilla.rb --random --out out.wav   # random progression, random drum pattern
ruby dilla.rb --progression 9 --drums dilla_shadow_full --profile dilla_shadow \
    --bpm 91 --out out.wav             # Fall in Love, full Dilla pocket
ruby dilla.rb --showcase --no-video --out out.wav
ruby dilla.rb --showcase --rig trym --out out.wav  # TRYM3000 master: darker top, narrower image, -13.3 LUFS
ruby dilla.rb demo-each                # catalogue, one mp3 per track + manifest
```

Flags: `--progression N|id --drums ID --profile NAME --groove 0.85-1.25
--bpm X --bars N --kit K --voice V --rig R --sonitex P --sonitex-instances N
--vcs 0-1 --drum-balance ±dB --chord-balance ±dB --seed N --performer ID
--mp3 --video/--no-video --overwrite`. Existing WAVs, MIDI files and sidecars are
protected by default; pass `--overwrite` deliberately to replace regular files.
Symlink and non-file destinations are always refused. This also applies to
`demo-each` and `industrial-techno`. Kits: kit_dust / kit_break / kit_basement. Rigs:
dilla_night / basement / dub_stairs. Sonitex wear: subtle / boom_bap /
aggressive_lofi / phone_wear. Groove profiles: dilla_shadow /
behind_the_beat / late_snare / on_grid.

`dilla_v2.rb` is an alternate renderer, not the default. Use
`ruby dilla_v2.rb --progression blue_hour --bars 8 --out new.wav` for a
technical comparison. It accepts catalogue IDs or the one-based numbers from
`--list`, 1–128 bars and 50–200 BPM. It writes a new WAV only and never replaces
an existing path. A successful render does not establish listening quality.

## Record-sourced harmony

`--list` marks the source tier: `[record]` is restored from the historical
artist-transcription table, `[chart]` is a separately retained published chart,
`[study]` is an engine exercise rather than a song transcription, `[original]`
is authored in the current catalogue, and `[recovered]` is lower-confidence
recovery material. Keep duplicate recording aliases as source notes or chord variants,
not extra tracks.

Examples:

```sh
ruby dilla.rb --progression time_donut --seed 7 --out time.wav
ruby dilla.rb --progression fall_in_love --seed 7 --out fall_in_love.wav
ruby dilla.rb --progression get_dis_money --seed 7 --out get_dis_money.wav
ruby dilla.rb --progression climax_slum_village --seed 7 --out climax.wav
ruby dilla.rb --progression so_what_miles --seed 7 --out so_what.wav
ruby dilla.rb --progression never_catch_me_flylo --seed 7 --out never_catch_me.wav
```

The restored material includes Dilla-produced Slum Village records, Dilla's
`Time (The Donut of the Heart)`, Ahmad Jamal's `Pavanne`, Miles Davis's
`So What`, D'Angelo recordings, and a separately labelled Flying Lotus chart
reference. Chord spellings from the old charts (including slash-bass and
source-specific aliases) are preserved, and historic named MIDI grips take
precedence over generic shell voicings.

Melody evidence is narrower than the chord corpus: the old tree retained a
measured six-note sample/chop contour for the `Time` profile and legacy
profile pitch material, but not complete note-for-note lead transcriptions for
every record. Those motifs are identified as such. Other melodies are generated
from chord tones and the selected scale, with stepwise voice-leading; they are
not presented as recovered song melodies.

A render writes `<name>.wav` plus three sidecars: `.quality.json` (measured
peak, crest, LUFS estimate, stem energy shares), `.session.json` (what was
arranged: voicings, pattern, fills, sample plan) and `.provenance.json`
(seed, performer, every flag, invocation mode/style, renderer and
`lib/analog_synth.rb` digests, every `data/*.json` digest, and the supplied
sample loop's path/size/SHA-256 when it is available). A missing or symlinked sample source is recorded as
unavailable, not treated as a reproducible input. The guarded replay command below now checks the exact Ruby engine/version/platform,
renderer/data source set, original WAV and content hashes of the session and
quality sidecars before it attempts a WAV-only rerender. It still refuses
sample-loop takes until the decoder version and rights attestation can be
proved. A seed alone never reconstructs a take whose other inputs or renderer
have changed.

These profiles and controls describe compositional techniques, timing and
production choices; they do not promise imitation of a named artist or exact
artist-style fidelity. A melody is called recovered only when its source
supports that claim; generated voice-leading remains generated. A sample or
reference source must be operator-supplied and rights-cleared; a URL, artist
name or model output is not a rights grant. Preserve source material and the
prior approved take before replacing or grading an export. The sidecars record
render measurements and generation provenance, but neither a LUFS/FFT result
nor a seed establishes musical quality, rights or consent. Final listening
acceptance is a separate human decision and must be recorded separately from
automated tests.

Replay a supported WAV take only when the exact Ruby runtime, renderer
source set, original WAV, session sidecar and quality sidecar still match their
recorded fingerprints:

```sh
ruby dilla.rb reproduce /path/to/take.provenance.json --out /path/to/replay.wav
```

Replay supports the pure-Ruby render, random and showcase paths. It writes a
new WAV only, never replaces the source take, and reports `BYTE_MATCH` only
when the new WAV hash equals the original. It refuses sample-flip renders
because the historical receipt does not pin the FFmpeg decoder version and
rights attestation; it also refuses older receipts without sidecar hashes or
renders whose source/runtime has changed. MIDI, MP3 and video companions are
not regenerated. A byte match proves deterministic output, not listening
acceptance.

Audit a completed WAV without pretending a machine has listened to it:

```sh
ruby dilla.rb audit /path/to/render.wav
```

The `.audit.json` report checks RIFF/WAVE structure, delivery format, required
sidecars, render size and SHA-256, and seed/arrangement agreement. It records
peak/RMS/crest/LUFS measurements and a manual listening checklist. Technical
success remains **INCONCLUSIVE** until a person has auditioned the full render;
the command never turns structural checks into a claim about sound quality.

## Reference — learn from a recording

```sh
ruby dilla.rb reference https://www.youtube.com/watch?v=… [--style j_dilla]
ruby dilla.rb reference ~/crate/rights-cleared-loop.wav --no-stems
```

The reference analyzer is now **Ruby + standard library only**. It decodes
PCM/float WAV, downmixes and resamples to 22.05 kHz, runs a windowed FFT, and
measures tempo/confidence, onset density, offbeat share, timing spread, swing,
mix-band energy shares, brightness, key/chord changes, melody range/density,
16-step kick/snare/hat grids and section energy. It also reports peak and RMS level, near-full-scale sample count and percentage, and near-silence percentage over the analyzed segment; these are signal measurements, not a noise classifier or a substitute for listening. Its output is finite,
sorted JSON; the profile lands at
`profiles/<style>/latest_profile.json` for MASTER's media intent.

For a URL, the optional acquisition step uses the **yt-dlp executable** and
local FFmpeg. A local audio file is decoded by FFmpeg. Browser cookies remain
operator-supplied through `DILLA_YT_COOKIES` or
`DILLA_YT_BROWSER`; the tool never searches for credentials. The reference
analyzer itself needs no Python, NumPy, SciPy, Demucs, native gem or hosted
service. The migration deliberately removed automatic Demucs separation:
pocket and energy estimates are mix-derived, not claimed as isolated stems.
`--no-stems` remains accepted as a compatibility flag. Analysis is capped
at 600 seconds; `--max-duration S` can request a shorter initial segment.
Source audio must remain operator-supplied and rights-cleared; the tool
analyzes, it does not redistribute.

## Sample flip

```sh
SAMPLE_LOOP=~/crate/rights-cleared-loop.wav ruby dilla.rb --progression 9
# --sample-vol 0.42  --sample-weight 0.6  --sample-slices 8
```

Decodes at most 24 seconds through local ffmpeg, estimates each slice's
pitch classes, picks chord-aware chops deterministically, and mixes them
before the final tape stage. `--sample-vol` is the chop's gain, `--sample-weight`
its share of the mix, `--sample-slices` the grid.

## Where renders go

`DILLA_OUTPUT_DIR` or `STUDIO/repligen/output_paths.rb` decides: the dated directory
under `$XDG_DATA_HOME/dilla-renders/`, falling back to `~/Downloads/dilla-renders/`.
`ruby dilla.rb output-path dilla-render-directory` and `output-path
reference-root` answer the same policy for MASTER. `out/`, `samples/` and
`crate/` inside this directory are yours; none of it is tracked.

`dilla_reference.wav` and its `.provenance.json`, `.quality.json` and
`.session.json` sidecars hold the canon-checked Ruby reference take, so a
checkout can audition the engine: the `j_dilla` style (players, Ebm, 93 BPM,
24 bars), measured 6/6 inside the canon envelope in
`render_evidence/render_vs_canon_20261124.json`. The seed reproduces it byte
for byte:

    ruby STUDIO/dilla/dilla.rb --style j_dilla --bars 24 --seed 20261124 \
      --out STUDIO/dilla/dilla_reference.wav --overwrite

`dilla.wav` is the browser demo exported from `dilla.html` (preset The Late
Bus, seed 20261223). Its sidecars name the renderer, analog stages and measured
metrics. `dilla.rb audit` accepts only Ruby renders, so it audits
`dilla_reference.wav`, not the browser take.

## TRYM3000 browser renderer

`dilla.html` (one self-contained page: markup, styles and engine) reads the `tonejs_profiles.trym` adapter in this catalogue. The adapter reuses `kit_break`, `prophet_5` and the dry `basement` rig, then maps their kit tuning, voice brightness and room sends into the browser's Tone.js instruments. The adapter is a translation layer: it does not claim that a Tone.js synth is the same instrument or circuit as Dilla's Ruby renderer.

Open `dilla.html` directly in the browser, from any directory. Tone.js 14.8.49 and its MIT license are embedded; no companion files, server, build step or CDN are required. The embedded library must match `vendor/tone/Tone.min.js` exactly (enforced by the regression suite). Local files use the embedded sound profile; HTTP pages can load the shared catalogue.

New sessions start with Concrete (138 BPM). Industrial, Hard Techno and HATE Style remain available (140–165 BPM across the three presets). The original `hate-pummel` and `hate-grind` four-on-the-floor patterns, sub-bass, dissonant stabs, acid and drone patches remain available. Industrial styles use a restrained Pocket; Drive controls dedicated drum saturation independently of Tape. Saved sessions restore their own settings. Non-HTTP pages always use the embedded catalogue, even when the browser reports `file://` rather than `null` as its origin.

### TRYM3000 design and acceptance

The preferred reference is the outlined TRYM3000 mobile studio: left-aligned
Swiss hierarchy, restrained berry/plum accents on paper/blush, compact transport,
track and progress, tempo/key/generate, instrument knobs, drums, mixer/FX,
sequencer and navigation. The monochrome and red/cobalt industrial studies offer
alternative grouping and signal clarity, not a second default palette. Preserve
the Unix-style terminal and every working music control; disclose advanced
parameters without hiding playback, mute, sequencing or recovery. Reference
instrument names and hardware-inspired effects describe design intent, not
calibrated emulations.

Use MASTER's existing `/fix` council for 10–50 materially distinct design
alternatives on the same engine and session contracts; retain the strongest
compatible parts after reciprocal critique. Do not fork the embedded graph,
compiler, catalogue or control state for visual variants. See the operator's
[/fix Design Playbook](https://chatgpt.com/space/page_da7f02e00edc81918e1403fa88c279c6)
for the living review register; the repository remains the implementation owner.

The output watchdog reports scheduled voices without measurable output after three seconds;
it cannot establish speaker audibility. Offline WAV export logs sample peak, RMS,
crest factor, clipping, nonfinite samples, a cubic intersample estimate and gated
K-weighted integrated loudness estimate. These are not calibrated compliance meters.

Run the dependency-free Chromium smoke test with Node 22 or newer:

    node STUDIO/dilla/test/trym_browser_test.mjs

Set `CHROME_BIN` for a nonstandard Chromium path; set `TRYM_SCREENSHOTS` to
an output directory to retain the four screenshots. Set `TRYM_SUSTAIN_TEST=1` for a 12-second hosted playback check and
`TRYM_RENDER_TEST=1` for a four-bar stereo render using native OfflineAudioContext.
The test checks local
file and HTTP playback, narrow and wide layouts, trusted pointer/touch Play,
measured output, quantized scenes, pause, and the audition gate. It does not
prove physical speaker output or Safari/Firefox behavior.

Acceptance requires actual narrow and wide browser renders, keyboard/touch and
reduced-motion checks, an explicit user-gesture audio start, audible song playback,
non-silent master output, transport and mixer/FX response, sampler/sequence editing,
session restoration, recording and WAV/MIDI export. Test both file and hosted
contexts. Compare an isolated diagnostic tone and the song at the final output
when levels disagree; a successful event compiler or intermediate meter is not
audibility proof. Record browser, viewport, commit and observed result; unrun
checks remain inconclusive.

### Browser demo take (2026-12-23)

## The preset menu

The page opens on **Splinter Moon**, a slow, hard piece (82 BPM, Dm9 to G13sus
to Cmaj9, an OB-6 pad), not on the club track. The menu is curated, not
collected: **ten presets** where there were thirty-four hip-hop and six techno.

- **Ethereal** (slow, wide): Evening Canon, Choir Loft, Afterglow.
- **Hard** (drums that leave the 2 and 4 backbeat): Splinter Moon, Concrete
  Knock, Off-Grid Rattle.
- **Soul**: Life Study (the "Life" progression over classic boom-bap drums) and
  Concrete Soul (the industrial grid under the same chords, 128 BPM). The
  one-click club button loads Concrete Soul.
- **Techno**: Pressure Print (128 BPM) and Submarine Divorce (132).

What decided the cuts, all measured in this repo:

- **Voice leading.** `data/music_theory.json` asks for inner voices within a
  fourth, no doubled 7th and a playable range. `test/voice_leading_test.rb`
  holds the five written pieces to it. Butter, Glow and Dreamscape each double a
  7th; Coltrane Soup moves its voices 6.6 semitones a chord on average; they
  left the menu. Their progressions stay in the harmony list. Voice-leading
  distance was the most consistently useful feature in an energy-based model fit
  to classical, pop and jazz corpora, strongest for jazz (arXiv 1807.00790). The
  audit pairs voices by position, so rootless and shell voicings read worse
  than they sound; it ranks, it does not judge.
- **Industrial grid.** Attack Magazine’s industrial-techno beat is 126–130 BPM
  with a four-on-the-floor kick, offbeat hats and a clap on 2 and 4; its dark
  Berlin beat claps only on the second kick of the bar. Pressure Print and
  Submarine Divorce sit in or beside that window; the 138–154 BPM tracks left
  the menu. Industrial techno itself grew from Throbbing Gristle and Cabaret
  Voltaire (mid-1970s), through EBM, to Birmingham in the 1990s (Regis and
  Surgeon, Downwards). The sources gave no drum programming for Birmingham, so
  none is claimed.

`splinter` is the new drum pattern: a displaced snare on steps 6 and 14, kicks
on 0, 3, 7, 10, 13 and 15, accented hats in a 3-3-3-3-4 grouping and rolled
ghost notes. It lives in `data/dilla.json` and the page, and a test holds the
kick row of both to one another.

`afta_breath` in `data/music.yml` (grooves) is a **[study]** groove: a softer relative
of `dilla_classic`. Its numbers are authored, not measured, and claim no
imitation of any artist.

`dilla.wav` is the committed browser demo. It renders the original gospel and
broken-beat study "The Late Bus", now named Off-Grid Rattle (48 bars, 85 BPM, 136.82 s) with seed
20261223, a 30% fugue layer and the analog desk below. Measured: peak −4.11
dBFS, RMS −18.09 dBFS, crest 14.0 dB, stereo correlation 0.597, LUFS estimate
−16.4, 0 clipped and 0 invalid samples. SHA-256
`d78e85f715ca1c693c0a3030ab2c5c16dc699c37aeaf4e2ab58b676865dea967`. Export it
from the page: load Off-Grid Rattle (the recorded files keep the name it had), set seed 20261223, then press WAV. The only
post-export edit removes 4.56 s of digital silence below −80 dBFS from the tail
and leaves 0.5 s; no audible sample changes.

The take applies research rather than transcribing records:

- J Dilla: loose MPC timing, straight and swung feels side by side, short
  chopped loops ([J Dilla](https://en.wikipedia.org/wiki/J_Dilla),
  [Donuts](https://en.wikipedia.org/wiki/Donuts_(album))). The engine uses
  swing 34, pocket 72, per-lane groove offsets, soft quantization, ghosts and
  seeded variation.
- Bach: a fugue states a subject in imitation, then adds answer,
  countersubject and pedal ([Fugue](https://en.wikipedia.org/wiki/Fugue),
  [Counterpoint](https://en.wikipedia.org/wiki/Counterpoint)). The fugue lane
  supplies all four in Werckmeister I tuning.
- Ahmad Jamal: space, restraint, vamps and orchestral trio texture
  ([Ahmad Jamal](https://en.wikipedia.org/wiki/Ahmad_Jamal)). The arrangement
  drops drums and bass for the breakdown and returns them at the second drop.
- Ethio-jazz: pentatonic qenet modes (tezeta, bati, ambassel, anchihoy) fused
  with jazz ([Ethio-jazz](https://en.wikipedia.org/wiki/Ethio-jazz),
  [Music of Ethiopia](https://en.wikipedia.org/wiki/Music_of_Ethiopia)). This
  take does not implement qenet; the gap is recorded, not claimed.

Analog emulation is a STUDIO-wide rule: model the physical process, name the
stage, and prove each claim with a code path and a test. `postpro/analog_capabilities.rb`
owns the 200-direction inventory and states that the inventory is not proof.
This take engages tape saturation (`tapeSat`), transport wow and flutter
(`driftLFO` on playback speed), console band-limiting, phase rotation and
asymmetric saturation (`recordingStages`, `masterWear`), sampler and record wear
(`drumSonitex`), vinyl warp, hiss and crackle (`vinylNoise`, `crackleNoise`),
drum drive, per-stroke tune and decay drift, and Werckmeister tuning. Directions
without a code path and a test remain unverified.

Audit 2026-12-24: the Ruby chain (`dilla.rb`) was read direction by direction.
Eight of the 65 DILLA directions carry a code path and a test under
`AnalogCapabilities::IMPLEMENTATION_STATUS`, the newest being
`cassette_wow_random_walk` through `Sonitex#drift_channel!`. Directions the Ruby
chain does not model stay unverified: choke groups, tape start and stop, splice
clicks, print-through, console crosstalk, chamber reflections, stylus
mistracking, triplet intrusions, pattern mutation, call-response fills and
velocity curves. The browser chain (`dilla.html`) awaits the same audit.

### TRYM3000 recording chain and song mode

New sessions run a 64-bar arrangement (intro 8, build 8, first drop 12, breakdown 8, rebuild 4, second drop 16, outro 8) with section-specific instrumentation, fills, harmonic transposition and an outro fade. Song/Loop switches arrangement playback; WAV and MIDI follow the same event compiler. The default patch pair is Prophet-5 and Juno-106 inspired.

Five native parallel console strips add band-limiting, frequency-dependent phase rotation, asymmetric saturation and program-dependent dynamics. The recording-wear path adds tape, vinyl warp, hiss, crackle and quantization. Where the browser permits an embedded AudioWorklet, a state-dependent saturator and sample-and-hold resampler augment the native path; otherwise it keeps native waveshaping and quantization. The output reduces stereo side information below 90 Hz and uses tempo-aware musical ducking and gentle compression. Clean / color toggles the extra texture settings, not the essential mixer or safety limiter.

Engineering references: Todd Fairall, Bob Power, David Kennedy and Dave Cooley, [Engineering Dilla (Reverb)](https://reverb.com/news/engineering-dilla-how-j-dillas-classic-albums-were-mixed-and-mastered); Tony Ware, [Flying Lotus, Electronic Musician, October 2012, pp. 37–42](https://www.worldradiohistory.com/Archive-All-Music/Electronic-Musician/2012/Electronic-Musician-2012-10.pdf). These describe project-specific studio chains, not universal artist settings. TRYM3000 implements inspired approximations; no original hardware or plugin impulse-response calibration is claimed.

The front panel has eight lanes (kick, snare, clap, closed hat, open hat, bass, keys and pads), 8/16/32/64-step patterns, 16-step banks, per-lane lengths, and Pocket, Drive, Dust and Space macros. The step menu edits velocity, timing, probability, ratchets, gate, pitch and loop conditions. Pocket scales both swing and microtiming; its timing offsets are original engine choices, not measured Dilla transcriptions.

The sampler accepts local audio, detects transients or divides the source into sixteen equal slices, and sequences slices with pitch, reverse, gate and offset controls. Session JSON, local autosave and share links retain the sample settings, not the audio bytes: reload the original sample after reopening a session. Use samples you have permission to use.

Live playback and WAV export share the instrument graph and chronological event compiler. MIDI export uses the same compiled notes and timings at 480 PPQ. Session and FX seeds reproduce scheduling decisions; analogue modulation, generated reverb and browser audio implementations can still differ. Recording captures the final master output. The shared Ruby catalogue provides instrument and voice settings, not a promise of sample-identical output.

Run the event regression with Node.js (standard library only, no install):

    node STUDIO/dilla/test/trym_events_test.mjs

It exercises extreme tempos, all step counts, polymeter, swing, ratchets, event ordering, seeded repeatability, mute/probability, session restoration, MIDI structure and sample slicing. It does not test browser Web Audio. Open the page, play, record, export a WAV and audition the result before claiming sound-quality parity.

## Tests

`cd STUDIO && rake -f repligen/Rakefile check test` — the dilla suite covers the CLI contract
MASTER parses, chord parsing and voice-leading, deterministic seeds, mix
balance, the sample-flip bounds, the reference profile schema and the
analyzer's tempo measurement. Full-catalogue renders are a session activity,
not a test.

## Composed profiles and offline score export

The curated showcase is a section-aware 24-bar form, not one progression looped across the entire render. Each section can select a progression, drum grammar, active lanes, source patch and target patch; patch changes are crossfaded sample-by-sample over the section.

Use `--style` to select a local production profile: `j_dilla`, `flying_lotus`, `jazz_soul`, `funk`, `ambient`, `drum_and_bass`, `noise_sound_design`, or `royksopp`. The FlyLo profile is an original jazz-fusion/electronic study based on the existing Coltrane Soup harmonic study and the FlyLo broken-beat pattern; it is not represented as a track transcription.

The optional scale-locked FM accent lane is mixed under the main harmony. Use `--foley` to request it on a normal render. `--midi` writes the sequenced score as a multi-track Standard MIDI file; `--midi-out PATH` selects its destination. The core score, instruments and export are Ruby-only and require no Replicate, OpenRouter, Python packages, or paid API.

A new soul-clap lane is synthesized locally from staggered filtered-noise bursts. Swing, timing offsets and recurring step deviations are independent profile controls: repeated lane/step positions retain their calibrated timing relationship across the arrangement rather than receiving unrelated random offsets every bar. Tape wow/flutter now modulates sample position (transport speed) rather than only changing channel amplitude, with a speed-specific head-bump stage.

## Ableton Live Set recovery

A Live Set (`.als`) is normally gzip-compressed XML. The recovery tools read
the composition stored in that document; they do not pretend that referenced
audio samples or native Ableton/third-party plug-in devices are embedded in
the XML.

First copy the *whole project folders*, not only the `.als` files, so their
`Samples/` assets remain alongside the sets. For a Google Drive remote
configured in rclone:

```sh
rclone copy "gdrive:Ableton Projects" "$HOME/Ableton-Archive" --progress
```

Inspect and export a set (the parser also accepts extracted, plain XML):

```sh
ruby STUDIO/repligen/bin/studio ableton inventory "$HOME/Ableton-Archive" --export-all
ruby STUDIO/repligen/bin/studio ableton export "$HOME/Ableton-Archive/My Set/My Set.als"
ruby STUDIO/repligen/bin/studio ableton midi "$HOME/Ableton-Archive/My Set/My Set.als" --out recovered.mid
ruby STUDIO/repligen/bin/studio ableton midi "$HOME/Ableton-Archive/My Set/My Set.als" \
  --out recovered.mid --wav recovered.wav --soundfont "$HOME/SoundFonts/bank.sf2" --analog
```

The directory form scans every `.als` recursively and writes an inventory with
tempo, time signature, track/clip/note counts, audio references and per-file
errors; one damaged set does not stop the scan. Add `--export-all` to also
write a JSON composition archive and standalone Ruby archive beside every
valid `.als`, preserving the source directory structure. The single-file form writes a
versioned JSON composition archive and a standalone Ruby DSL archive beside
the source by default. Override destinations
with `--json PATH` and `--ruby PATH`. The MIDI command emits one track per MIDI track, preserves beat-domain clip
positions and note lengths, expands enabled clip loops, pairs every note-on
with its note-off, and routes tracks named for drums/kits/beats to MIDI channel
10. Its optional `--wav` mode invokes a local FluidSynth binary and SoundFont;
`--analog` then creates a second, processed WAV using FFmpeg's soft-clip,
vibrato and low-pass filters. The neutral FluidSynth WAV is never overwritten. Change tick resolution with
`--ppqn N` (default 960).

The parser extracts the project tempo and time signature, track identities and
names, MIDI/audio clips, clip positions and loop points, note pitch/start/
duration/velocity/enabled state, audio-file references and supported automation
event points. It does not reconstruct audio bytes, execute warp processing, interpret Groove
Pool semantics, or re-instantiate native instrument devices, effect racks or
plug-in state. Warp-marker positions and relative/absolute sample paths are
preserved when present in the set. Keep the
original `.als` file and complete project directory as the source of truth;
the JSON/Ruby archives are durable composition records, while the MIDI file is
the portable performance.

For a software-instrument render, the exported MIDI can be played through a
locally installed FluidSynth and a SoundFont (for example,
`fluidsynth -ni -r 44100 -F recovered.wav -T wav bank.sf2 recovered.mid`),
then optionally processed with local FFmpeg filters. Those are optional render stages: parsing, JSON/Ruby
export and MIDI generation need no network, API key, Python package or gem.
Check a local FFmpeg build with `ffmpeg -filters` before relying on a
particular analog filter.

## Ableton recovery — DeepSeek handoff

Treat the original `.als` and complete project folder as immutable source
material. Inventory first; do not begin by opening and saving projects in a
different Live version. The recovery tools are offline and source-preserving:

1. `bin/studio ableton inventory PROJECTS --export-all` recursively indexes
   every set, reports parser failures without stopping the batch, and writes
   per-set JSON and Ruby archives beside valid source sets.
2. `bin/studio ableton export SET.als` extracts the composition model:
   project tempo/time signature, track identities, MIDI/audio clips, beat
   positions, loop windows, note pitch/duration/velocity/enabled/release
   velocity, sample references, selected automation points and warp markers.
3. `bin/studio ableton midi SET.als` converts MIDI clips into a multitrack
   Standard MIDI file at 960 PPQN. It retains tempo and meter, expands enabled
   clip loops, plays pre-loop pickups once, skips disabled notes, pairs note-on
   and note-off, preserves release velocity, and routes drum-named tracks to
   channel 10.
4. Optional local rendering uses FluidSynth plus an operator-supplied
   SoundFont. FFmpeg's analog pass writes a second file; the neutral render is
   retained. Both external stages have a wall-clock timeout and write through
   temporary files so a failed render does not replace a previous result.

The archive is not a reconstructed Ableton project. It does not contain
referenced sample bytes, run warp processing, restore Groove Pool behaviour,
instantiate Ableton or third-party devices, recreate plug-in state, or
faithfully restore every automation/device envelope. Relative and absolute
sample paths are references only. Preserve the full project folder and
compare the archive's sample-path references against its `Samples/` tree.

When the Live Sets are supplied, the recovery pass should:
- inventory every set and group related versions without overwriting them;
- resolve sample references against the accompanying project assets and
  record missing, duplicate and ambiguous matches;
- compare clip/loop/warp metadata and MIDI note counts across versions;
- export separate MIDI tracks and available reference audio for inspection;
- identify unsupported device, plug-in, Groove Pool and automation state;
- use Ableton Live itself only for the remaining native-state export/freeze/
  flatten work, retaining untouched originals and writing recovered output to
  a separate destination.

Never report an ALS set as fully restored from JSON or MIDI alone. The final
recovery report must distinguish composition recovered, samples resolved,
native device state recovered, rendered audio checked, and still-unavailable
state.


## Render and recovery notes

The following material is retained here so Dilla has one project guide. The renderer, canonical composition data and recovery tools remain the implementation authorities.


### Dilla tree and workflow

Rebuilt 2026-11-22 after a sandbox recycle (the previous copy was lost
before push). This is the restored understanding from the archaeology of
`pub`, `pub2`, `pub3` and `pub4`, plus the session record. It is the
taste layer: what makes good music good here.

## What the histories taught

- **Chord material is never invented.** Loops come from tried-and-tested
  artist material — the favourite artists and the artists they sampled.
  This is the ORIGINAL AUTHENTICS law (2026-11-22) and it outranks
  convenience.
- **Honesty over decoration.** Every claim carries a published source.
  When a claim cannot be verified it is labelled and kept visible
  (`authentics_audit.still_unverified`), never silently dropped or
  silently kept.
- **Tiers protect the canon.** Sample-verified artist rows and published
  charts are performance material. Engine studies and originals are
  exercises — useful for motion and sound, never presented as the
  artists' harmony. The menu order
  (artist_verified → chart_reference → engine_study → engine →
  recovered) makes the tiering visible to callers.
- **The human feel is the point.** Dilla's drum feel sits behind the
  grid (swing 54±1), melody is a heard layer, bass supports at -14 dB,
  and the mix is judged by measured energy shares, not by ear alone.
  Two masters were rejected as "horrible" before the mix protocol
  existed; iterate-and-keep with sidecars is how we do not repeat that.

## Engine facts

- `Dilla::ChordParser` has no bare "C" or open-fifth quality; spell the
  closing dominant as `Cmaj` and record the grid assumption in the row.
- `evidence_policy` is version 2 (`published_form` timing status and
  `source_refs` added). `dilla_test.rb` pins it; `trym_defaults_test.rb`
  pins TRYM3000 markup defaults to engine boot values.
- TRYM3000 preset names (marvin, hathaway, wonder, tender) nod to artists;
  the loops are generic genre studies, not claimed transcriptions.
- TRYM3000's browser synth adapter lives in `data/dilla.json` and references
  the existing `kit_break`, `prophet_5` and `basement` entries. Its Tone.js
  mappings are an explicit translation, not a claim that WebAudio reproduces
  the Ruby engine's analog-style instruments. Kit levels/pans, voice pan, room
  sends and vinyl/crackle controls are mapped in both paths. Live play and WAV
  export share one instrument builder; source parity still requires a browser
  export and human audition before sound quality is accepted.

### Counterpoint layer and well temperament

The browser engine carries a third musical layer beside drums and harmony: a
fugue voice (`fugue` in the instrument registry) built from the sounding chord.

- Subject: eight notes climbing the chord ladder on the contour
  `0 2 1 3 2 4 3 2`, rhythm `3 1 2 2 3 1 2 2` sixteenths. The ladder is the
  chord's own voicing plus the octave above, so the answer can sit a fifth
  higher instead of folding back into the same register.
- Answer: the same line transposed a fifth and snapped to the ladder (a tonal
  answer in the fugue sense). Countersubject: the subject inverted about the
  second ladder tone, which keeps it playable above or below the answer.
- Pedal: the chord bass, only in the fourth bar of each four-bar group.
  Entries accumulate: subject, then subject and answer, then all three lines.
- Tuning: Werckmeister I (III), in cents from equal temperament, applied to
  this layer only — C 0, C# −9.775, D −7.820, D# −5.865, E −9.775, F −1.955,
  F# −11.730, G −3.910, G# −7.820, A −11.730, Bb −3.910, B −7.820. The home
  thirds stay close and the remote ones beat, which is the audible difference
  from the equal-tempered soul material underneath.
- Timing: independent, repeatable lanes rather than one global swing. Subject
  0 ms, answer +13 ms late, countersubject −9 ms early, pedal −6 ms, plus a
  ±3 ms per-bar offset seeded by bar and voice, and the existing MPC-style
  swing weighted per lane. That follows the recorded rule in
  `craft_research.mechanisms`: independent but repeatable timing lanes, no
  universal golden-ratio swing.
- Ornament: a fixed mordent (main, upper neighbour, main at 0/35/70 ms) closes
  longer notes on a seeded coin flip.

Controls: `fugue <0-100>` in the terminal sets the layer level. Soul presets
default to 62, techno presets to 0, and `fugue 0` silences it. Renders and
live play use the same scheduler, so exports carry the layer too.

Limits, stated plainly: this is an original engine study, not a transcription
of any Dilla or Bach work; the subject is generated from chord tones rather
than composed; the answer is snapped to the chord ladder rather than worked
out by hand; and no measurement here claims beauty. The 2026-12 browser smoke
test reports the layer scheduling (8 events in the first bar) and audible
output on file and http origins at both widths.

## The reference lane (canon input)

The operator's curated YouTube list — recovered verbatim from
`pub/index.html` at `a3185f4` — is the measurement canon for Dilla's
best work: J Dilla, Slum Village, Flying Lotus, Madlib, AFTA-1, Jay
Electronica, Samiyam, Chase Swayze, kemt, A. Mochi. The narrowed picks
(players, climax_girl_shit, microphone_master_remix, fantastic) go
through `ruby dilla.rb reference <rights-cleared URL or local audio> --style j_dilla`.
The Ruby standard-library analyzer measures the complete mix: tempo, swing,
onset density, harmony, spectral bands and energy. It does not separate stems,
so no isolated drum, bass or keyboard measurements are claimed. Mix-level
evidence about pocket and balance feeds the protocol above.

Sample identifications for the narrowed picks (WhoSampled, fetched
2026-11-22): Players <- Singers Unlimited "Clair"; Climax (Girl Shit)
<- Steve Miller Band "Space Intro" / "Fly Like an Eagle", Les McCann
"The Pleading"; Microphone Master (Jay Dee Remix) <- Clare Fischer "You
Call It Madness", Art of Noise "Opus 4", A Tribe Called Quest "Lyrics
to Go"; Fantastic <- Herbie Hancock "You'll Know When You Get There".

## Provenance note

The original understanding document and the audit commit were written
2026-11-22 but lost with the recycle before push. This copy was rebuilt
from the retained audit findings, curated-picks record and measurement
self-test result. The one-off scripts used to collect them are not part of
the maintained source tree. The content matches the lost commit's described
state; the git history of the rebuild starts fresh.


### Measured canon and render verdict

This directory holds the measured evidence that binds the engine to the
operator-curated Dilla canon. It follows `data/recovered_music.json`'s
`evidence_policy`: measurements are evidence of their class, never authority
over declared harmony; limits stay attached to the numbers.

The 2026-11-24 verdict describes engine 4.3.0; the 2026-11-22 verdict is
older still. Engine 4.4.0 changes melody motion, walking-bass note choice,
chord-voicing consonance and per-bar timing scatter, so those verdicts remain
valid history but do not describe the current engine. Re-render and re-measure
4.4.0, then audition it, before making a canon or quality claim about it.

## Files

- `measured_canon.json` — the full measured record: 13 rows measured from the
  curated list (SoundCloud title-matched with honest match classes) + 8 honest
  `no_match` rows. Per-stem band shares, onset grids, swing placement, tempo
  locks, mix chroma/Krumhansl.
- `render_vs_canon.json` — the 2026-11-22 closed-loop verdict: the rendered
  `dilla.wav` take (players, Ebm, 93 BPM, los_angeles) measured with the same
  analyzer and compared against the canon envelope. 6/6 bounded metrics inside
  the canon range. Superseded by the 2026-11-24 record for any claim about the
  current engine.
- `render_vs_canon_20261124.json` — the re-check on engine 4.3.0, take
  `players` / seed 20261124, which is the wav committed at
  `STUDIO/dilla/dilla_reference.wav`. 6/6 inside canon.
- The render-vs-canon sections below give the human-readable verdicts and
  their honest gaps, plus the two-stem-vs-four-stem method trap.
- `tools/` — the pipeline that produced the record:
  - `dilla_stem_analyze.js` — pure Node analyzer (stdin: f32le mono 22050 Hz;
    stdout: one JSON). Band shares, onset flux, tempo autocorrelation, 16-slot
    best-phase grid, swing residuals, chroma + Krumhansl.
  - `assemble_evidence.sh` — assembles per-track stem analyses into
    `measured_canon.json` (was run against the sandbox analysis workdir).
  - `render_analyze.sh` — demucs-separates a rendered WAV and runs the same
    analyzer on its stems + mix.
  - `compare_render_canon.js` — computes the canon aggregates and the
    render-vs-canon verdict table.

## Regeneration

The SoundCloud harvest and demucs runs happened outside this checkout (datacenter
IPs are bot-walled on YouTube; the curated ids are matched by title, never
remixed). The tools above are reproducible against any working directory of
downloaded audio; `dilla_stem_analyze.js` has no dependencies beyond Node.

## Pointers

- Compact per-track summary + players row evidence: `data/recovered_music.json`
  (`measured_canon`, `progressions[].measured_evidence`).
- Engine anchors derived from these measurements: `data/music.yml` (showcase)
  (players_showcase, 93 BPM) and `data/dilla.json`
  (`production_profiles.j_dilla`, groove_profile los_angeles).


### RENDER vs CANON — dilla_reference.wav (2026-11-22, take break_biscuit / players)

Question: did the rendered `dilla_reference.wav` get compared with actual Dilla beats?
Answer: yes — same analyzer, same demucs, same metrics, measured on both sides.
The render was demucs-separated (htdemucs) and analyzed with
`STUDIO/dilla/render_evidence/dilla_stem_analyze.js` (pure Node), exactly like the 13 curated
reference tracks. Full machine-readable verdict: `STUDIO/dilla/render_evidence/render_vs_canon.json`.

## Take identity (session sidecar)

- progression `players` (recovered), Ebm, 93 BPM, 24 bars, 64.54 s
- groove `los_angeles` (kick/snare 50, hat 53), kit `kit_dust`, rig `dilla_night`
- voices rhodes_mark1 -> wurlitzer_200a drift; sonitex subtle; sample not used
- declared swing nominal 54.0; **measured** swing placement 50.2 (see below)

## Metric comparison (drums stem, n=13 canon rows)

| metric | render | canon median | canon range | verdict |
|---|---|---|---|---|
| drum swing position (%) | 50.2 | 49.6 | 45.0 – 52.8 | PASS |
| on-grid share (16-slot) | 0.37 | 0.66 | 0.35 – 1.00 | PASS (laid-back edge) |
| off-8th residual (ms) | +1.9 | -1.5 | -47.7 – +19.8 | PASS |
| kick low-band share (<130 Hz) | 0.727 | 0.672 | 0.375 – 0.807 | PASS |
| snare mid-band share (bp@400) | 0.077 | 0.099 | 0.055 – 0.202 | PASS |
| hat high-band share (>5 kHz) | 0.018 | 0.018 | 0.002 – 0.033 | PASS |

6/6 bounded metrics inside the measured canon envelope. The hat share is the
exact canon median; kick/snare sit inside the canonical dusty balance.

## Tempo

- drums stem autocorrelation locks 61.4 BPM raw; mirror 61.4 x 3/2 = **92.1**,
  inside the canon window 85–95 and within 1 BPM of the declared 93.
- mix autocorrelation locks **93.0 BPM directly**.
- canon rows with an 85–95 mirror: 11/13 (the other two sit at half/double
  mirrors, as documented in the measured_canon record).

## Tonality

- render mix Krumhansl estimate: **D# (=Eb) major, r=0.75** — matches the
  declared Eb family of the `players` progression (Ebm9/Abm7/Fm9/Bbm7).
- canon estimates are weak-to-moderate single-method (median r=0.56,
  max r=0.77); per EXTERNAL_RESEARCH_IS_EVIDENCE_NOT_AUTHORITY no canon row
  overrides the declared harmony, and the render's own measurement agrees.
- chroma cosine similarity, render mix vs `players` reference mix: **0.734**
  (same harmony space; not audio identity).

## Honest gaps (kept, not hidden)

- Levels not compared: SoundCloud transcodes decode >0 dBFS on canon rows;
  levels are relative evidence only.
- `centroid_hz` unit is broken in the shared analyzer (~1e8); omitted rather
  than reported as Hz. Fix belongs to the analyzer, not to this report.
- Canon rows are 30 s previews / fan uploads (mono-transcoded); the render is
  a 64.5 s stereo mix. Window difference kept as-is.
- `sample_flip=null`: the render contains **no** Dilla audio material
  (`sample_rights_status: not_used`). The identity claim is measured groove +
  harmony + timbre protocol, not sample identity. TRUTHFUL_STATUS.
- Declared swing nominal 54.0 vs measured placement 50.2: the measurement is
  the evidence; the nominal is the engine's input, not the result.

## Method

demucs htdemucs -> per-stem band shares (kick <130 Hz, snare bp@400, hats
>5 kHz), onset flux peak-picking, tempo via onset-envelope autocorrelation
(55–200 BPM folded 60–180), 16-slot best-phase grid (+/-45 ms), swing from
off-8th residuals; mix chroma (FFT 8192 @ 22.05 kHz, 55–2200 Hz) + Krumhansl.
Canon: 13 measured rows from the operator-curated 22-track list recovered
from pub git history (index.html a3185f4), SoundCloud title-matched with
honest match classes.

### Re-check 2026-11-24 — engine 4.3.0, take players / seed 20261124

The verdict above was measured on 2026-11-22, before the analog work in
dilla 4.3.0 (per-stroke tune/decay drift, velocity-shaped click and crack, a
soft-knee tape stage). Nothing in that record covers this engine, so the
protocol was re-run on it rather than inherited.

Machine-readable record: `render_evidence/render_vs_canon_20261124.json`.

Take identity: progression `players` (recovered), Ebm, 93 BPM, 24 bars, seed
20261124, style `j_dilla` (drums `dilla_shadow_full`, kit `kit_dust`, voice
`rhodes_mark1`, rig `dilla_night`, groove `los_angeles`, sonitex subtle).
Wav SHA-256 `6361988…` identifies the reference take built at
`STUDIO/dilla/dilla_reference.wav`; build it with the command in "Where renders
go" to carry the audio these numbers describe.

| metric | render | canon median | canon range | verdict |
|---|---|---|---|---|
| drum swing position (%) | 48.6 | 49.6 | 45.0 – 52.8 | PASS |
| on-grid share (16-slot) | 0.39 | 0.66 | 0.35 – 1.00 | PASS |
| off-8th residual (ms) | -13.6 | -1.5 | -47.7 – +19.8 | PASS |
| kick low-band share (<130 Hz) | 0.738 | 0.672 | 0.375 – 0.807 | PASS |
| snare mid-band share (bp@400) | 0.082 | 0.099 | 0.055 – 0.202 | PASS |
| hat high-band share (>5 kHz) | 0.015 | 0.018 | 0.002 – 0.033 | PASS |

6/6 inside the canon envelope. Tempo: drums raw 62 folds to 93, mix locks
93.1 directly, inside the 85–95 window.

One engine edit came out of the re-check. The drum trigger carried a
5 %-probability ±32 ms "scatter tail" justified by a code comment rather than
a canon row. Measured both ways on the same take: with the tail, off-8th
residual -21.9 ms; without it, -13.6 ms, closer to the canon median of -1.5.
Both variants passed, so removing it is a move toward the median, not a
rescue. The tail is gone.

Method trap, recorded so nobody repeats it: a two-stem demucs pass
(`--two-stems=drums`) is **not** comparable to this record. On the identical
file it reported +36.3 ms and 53.8 % swing — outside canon — where four stems
reported -21.9 ms and 47.7 %. The two-stem "drums" output leaks bass and
chords into the stem and drags the onset picker. Canon comparisons use four
stems or nothing.

Honest gaps:

- Nobody has listened to this take. `dilla.audit.json` reads
  `technical_state: PASS`, `state: INCONCLUSIVE` because the listening
  checklist is unsigned. The metrics bound the groove and the band balance;
  they do not certify that it moves anyone.
- Key estimate: F minor, r=0.71, against a declared Eb progression. The
  analyzer's own `players` canon row estimates F major at r=0.26, and chroma
  cosine against the reference `players` mix is 0.844 (0.734 in the 2026-11-22
  record), so the harmony space matches even though the single-method key
  estimate disagrees. Not treated as evidence of a wrong key.
- Demucs here is 4.1.0 on torch 2.15 CPU; the canon rows were separated on the
  earlier host. Same model (`htdemucs`), same analyzer, different release.
- Levels not compared; canon rows are transcoded previews.
- `sample_flip=null`: no Dilla audio material is used. The claim is measured
  groove, band balance and harmony, not sample identity.

## Composition and listening

The recovered eight-stage musical arc is an optional composition form: `--form arc` (MASTER: “compose a beat with an emotional arc”). The offline `form_plan` API accepts a form and 1–128 bars. It shapes the score's foreground, optional percussion density and articulation over the whole duration, preserving kick/snare anchors, supplied notes, lane timing and the existing measured-canon showcase. In the arc, original melody generation also reuses an interval contour adapted to allowed chord/scale pitches and favours motion against the bass where candidates permit; a supplied melody bypasses that process. Arc renders without an explicit duration or arranged showcase use sixteen bars. Short explicit durations sample the arc rather than pretending every phase fits. `--form unchanged` is the A/B control. The phase targets are authored heuristics from [pub4's Beauty Engine](https://github.com/anon987654321/pub4/commit/d70c1a4fb11bdbc920ce68cec8d553a9f4d2e13e), not measured listener preferences. The session records planned phases and actual per-bar score onset counts and velocity sums; these are not audio loudness, perceived tension or artistic approval. The form is recorded in replay flags.

The catalogue's `craft_research` retains the historical reference-study provenance, compositional mechanisms and measurement limits. The current measured canon takes precedence over old speculative timing numbers. Groove is a relationship between instrument lanes; a full-mix beat tracker cannot measure each lane, and more random timing error is not more groove. Choose sounds for complementary timbre and phrase function before EQ, saturation or mastering. Compare level-matched takes; a byte match or a technical metric never establishes musical beauty.

`ruby dilla.rb compare TAKE.wav OTHER.wav` (or API `compare_takes`) verifies adjacent WAV/quality/session receipt hashes, reports the arrangement and metrics, and suggests playback gains from the available LUFS estimates. It does not change playback or pick a winner. Sample peaks now inspect both stereo channels at every sample before PCM quantization; they are not oversampled true peaks. Older receipts lack that basis and must not be treated as directly comparable peak measurements.

After listening, `ruby dilla.rb review TAKE.wav --decision approve --sha256 HASH` or `reject` records the explicit operator decision in the existing provenance, preserving history and the WAV bytes. The automated API render action refuses this review command. Technical audit remains separate.

### Original track presets

Select **Track presets**, Load, then Play. Six original four-bar scores expand
into 96–104-bar arrangements: Sublevel (132 BPM, D minor), Glass Transit
(142 BPM, A minor), Iron Bloom (150 BPM, E Phrygian), Tidal Lock (136 BPM,
C minor), Meridian (140 BPM, G minor) and Black Current (146 BPM, F minor).
Each includes percussion, bass, keys, pads, mix, patches, effects and a fixed
seed. Loading replaces the active take; Undo or Compare A/B restores it.
Unlock instruments first. Generate varies the selected composition rather
than switching genres. No external recordings required.

### Restrained preset revision

All named styles load repeatable settings rather than random ranges or stale
unlocked steps and effects. The six original tracks retain their melodic identity
with fewer notes, shorter gates, less rumble, reduced delay and reverb, and a
lighter kick-to-harmony balance. Generate remains available for variation.

## Dilla v2 render smoke test

At `4d5b27b1`, the v2 renderer and its data matched the bytes at the start
of the run (`8a14f414`). All 14 IDs from `dilla_v2.rb --list` produced
nonempty RIFF/WAVE files with `--bars 8 --seed 42` in a temporary directory.
Listening, comparison with the original renderer and catalogue discovery
require separate evidence.

### Shared scores and audition

`dilla.rb` owns the authored scores and restored studies. Run
`ruby STUDIO/dilla/dilla.rb mirror` after editing them. The generated HTML
still plays by itself, without Ruby or a network connection.

```sh
ruby STUDIO/dilla/dilla.rb audition pressure-print --out /tmp/pressure-print.wav
ruby STUDIO/dilla/dilla.rb audition archive-slum_village --out /tmp/slum-village-glow.wav
ruby STUDIO/dilla/dilla.rb audition flying_lotus --out /tmp/flying-lotus.wav
```

Audition renders four bars against a −17 LUFS reference, with a −2 dBFS ceiling
and no sampled record. The two engines share score data, not identical DSP.
For strict replay of a pre-consolidation take, use its original repository revision.
