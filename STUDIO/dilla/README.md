# dilla — the STUDIO beat engine

`dilla.html` is the only engine. It is one self-contained page: the sequencer, the synths,
the drum machines, the mixer, the FX chain and the exporters run in the browser, with Tone.js
vendored inside the file. Open it from disk or serve it; it needs no build and no Ruby.

The Ruby engine (`dilla.rb` and its libraries) was removed on 2026-12-25. It made worse
music than the page. The research below was measured with it; it describes the music the
page is held to, not code that still exists.

## Use

Open `STUDIO/dilla/dilla.html` in a browser and press **Play** (or Space).

| Control | What it does |
| --- | --- |
| Play, Stop, Panic | Space plays or pauses, S stops, Esc silences everything |
| Generate (R) | New composition inside the chosen style; never switches the style |
| Audition, Load | Hear a piece from the library, then load it |
| Tap, steps | Tap tempo; the step button cycles 8, 16, 32 and 64 steps |
| Launch, Capture scenes | Start a scene at the next bar; record the scene order for export |
| Undo, Redo, Compare A/B | Ctrl+Z, Ctrl+Shift+Z; swap the current and previous generated take |
| Compose & chop | Slice a sample you supply (equal slices or found transients) into a motif |
| Record, WAV, MIDI | Record the live output in the browser; export the take as WAV or the notes as MIDI |
| Save, Load, Share | Session files; Share copies a link |

Views: Studio (performance, step sequencer, mixer), Library, FX, Dream and Song.
Sample chopping takes only audio the operator supplies and holds the rights to.

## Pieces

Hip-hop: Evening Canon, Splinter Moon, Afterglow, Concrete Knock, Choir Loft.
Techno and club: Pressure Print, Submarine Divorce, Crying Photocopier, Angry Toaster,
Dentist at 4 AM, Industrial Techno x Dilla Soul, Los Angeles Wake. The club styles hold a
four-on-the-floor kick on the grid; the hip-hop styles sit behind it.

## Files

| Path | Owner of |
| --- | --- |
| `dilla.html` | the engine, every table and the interface |
| `data/dilla.json` | the sounds and catalogue the page fetches (`./data/dilla.json`, or `/data/dilla.json` when RAILS serves it) |
| `data/music_theory.json`, `data/recovered_music.json` | theory rules and the sourced harmony rows |
| `data/music.yml` | measured evidence for two reference tracks, cited by `dilla.json` |
| `lib/analog_synth.rb` | analog voice models that `photo/postpro` shares for stills |
| `constitution.yml` | what a take must be and what proves it; extends `../constitution.yml` |
| `manifest.webmanifest`, `sw.js`, `icon*.svg` | the installable app |
| `vendor/tone/` | Tone.js 14.8.49, inlined into the page |
| `render_evidence/` | the measurements the data files cite |
| `dilla.wav` and its sidecars | the committed browser demo take |

## Tests

```
ruby STUDIO/dilla/test/constitution_test.rb       # law, owners, and that the page has every id it names
ruby STUDIO/dilla/test/trym_defaults_test.rb      # the page's defaults, tables and drum grids
ruby STUDIO/dilla/test/techno_grids_test.rb       # the seven techno grids and their tempo windows
ruby STUDIO/dilla/test/test_analog_synth_test.rb  # the shared analog voice models
node STUDIO/dilla/test/trym_events_test.mjs       # note events
node STUDIO/dilla/test/trym_browser_test.mjs      # the page in a browser
node STUDIO/dilla/test/trym_worker_test.mjs       # the page without a worker
```

`rake check test` in `STUDIO/repligen` runs the Ruby ones. A repair inside `STUDIO/dilla`
runs only that tree (`STUDIO_TEST_SCOPE=dilla`).

## Techno

Seven subgenre grids live in `TECHNO_STYLES` in `dilla.html`. Each has its drums, offbeat bass,
keys and pad, and a tempo window. `test/techno_grids_test.rb` holds every grid to the rules a
programmer checks by ear, and `trym_events_test.mjs` compiles four bars of each through the
real step compiler.

| Style | BPM | Swing | Drums |
| --- | --- | --- | --- |
| Detroit Machine | 130–136 | 0 | 909 four-on-the-floor, clap on 2 and 4, open hat on the offbeat, rim ghosts |
| Warehouse Berlin | 132–138 | 0 | Clap layered on a snare, hard open hat, driving sixteenth hats |
| Rolling Hard | 140–146 | 0 | Every sixteenth hat, kick roll into the bar, bass on every offbeat pair |
| Dub Chord | 118–124 | 56% | Soft kick, no clap, rims, offbeat chord echo |
| Minimal Click | 124–128 | 58% | Short kick, 3-3-2 rim clicks, ghost hats |
| Acid Line | 126–132 | 0 | 909 grid under the 303 line (`club-acid`) |
| Schranz Hammer | 150–160 | 0 | Kick roll, snare hammer on 2 and 4, eighth hats |

The 909 voices follow the machine: the clap is four noise bursts about ten milliseconds apart
through a band near 1.2 kHz with a short tail, and the hat is six square oscillators (205.3, 304.4,
369.6, 522.7, 540 and 800 Hz) over noise. Their level match the old voices to about 1 dB.

## Soundtrack for a film

`photo/selfie/selfie_film.rb --soundtrack FILE` takes a WAV you export from the page with
the WAV button. No Ruby code renders the beat any more.

## Research record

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

