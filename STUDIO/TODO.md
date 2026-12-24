# STUDIO backlog

Baseline: [`4dc75b0`](https://github.com/anon987654321/pub6/commit/4dc75b06d86b7873b548b9a19de10306babb4d23), 2026-12-13. Governed by [MASTER constitution](../MASTER/constitution.yml). This file owns the STUDIO entries moved from the [original execution index](https://github.com/anon987654321/pub6/blob/4dc75b06d86b7873b548b9a19de10306babb4d23/MASTER/TODO.md); [MASTER/TODO.md](../MASTER/TODO.md) retains cross-tree orchestration, historical receipts and the complete cosmetic inventory. Existing source and feature ledgers remain authoritative. Open items may be partial, evidence-only, blocked or awaiting a decision. No new runtime test or deployment is claimed here.

<!-- agent-execution-index -->
**Execute, do not re-plan.** Read the constitution and applicable AGENTS.md; this index does not override them. Start with the affected renderer, sequencer or pipeline and its nearest tests. Run `ruby MASTER/bin/master check STUDIO`; use deterministic render/replay evidence before listening or visual acceptance. Preserve original media and engines until replacement is verified. Do not incur provider charges or use private material without the existing gates.

1. Pull current main; inspect the selected unchecked row and its canonical owner. Prefer ready prerequisites, then small independent tasks. Historical receipts are context, not current proof.
2. Locate source and tests before editing. Define one observable acceptance condition; if already implemented, verify instead of rewriting. Reconcile duplicates at their owner.
3. Make the smallest coherent change. Run focused tests, then applicable integration checks. Record revision, command, result and remaining evidence gap. A skipped or unavailable test is not PASS.
4. Close only verified rows; preserve unresolved evidence and existing gates. If blocked, record the exact missing prerequisite and immediately select another ready row. Do not stop after a fixed number of tasks.
5. Reconcile upstream changes before publishing under existing authority. Never force-push, overwrite another agent's work or weaken a gate to obtain PASS.

For context economy, find unchecked rows with `git grep -n -F -- '- [ ]' STUDIO/TODO.md` from the repository root. Read only the relevant section and its evidence first. Do not copy the backlog into a second queue.

<!-- /agent-execution-index -->

## Current priorities

Current source review: `d9b741e7` on `main`, 2026-12-18. Offline on hosted Linux, Ruby 3.4.13: `check STUDIO` went from 15–20 ruby_long_method findings to 0 findings (INCONCLUSIVE from 70 unmeasured binary/oversized media files); the extraction split dilla CLI dispatch and the concrete render pipeline, repligen chain/client/promo, selfie evaluate/idea_picture/quality/selfie_series and the merethe LoRA prepare script. Dilla suites green (10 files, e.g. dilla_test 86 runs/1988 assertions, trym_defaults 60/827), postpro green except the pre-existing missing-libvips environment failures identical on the parent revision, repligen green except the same libvips load in chain_test, selfie green except the same libvips load in three suites and one idea_picture/lora_training case identical on the parent revision. Historical baseline and receipts below retain their original scope. No native runtime, listening or paid-provider acceptance is established by this source review.

1. PR [#81](https://github.com/anon987654321/pub6/pull/81) is merged: Dilla v2 input validation and no-overwrite publication landed. `dilla/engine_v2.rb` remains additive; preserve the original renderer. The [Dilla v2 render smoke test](dilla/README.md#dilla-v2-render-smoke-test) passed for all 14 progressions. Compare engines by ear, record listening evidence, and cover render/replay and catalogue discovery before consolidation.
2. Verify TRYM3000, timing, chord source tiers, dynamics, sequencing, instruments, analog texture and mobile install. Keep generated studies distinct from recovered material; require rights-cleared samples, provenance and actual audition. Verify the Rails playlist integration with authorized audio rather than inventing playable links.
3. Verify selfie subject consent, source rights, training prerequisites, valid credentials and explicit spend admission. Prior provider authorization failed; no training or spend followed. Do not relax dataset quality/consent gates or expose private datasets. Test action-specific consent, provider failure/retry, sidecars and likeness review.
   Current exact-source receipt, 2026-12-20: [`541956c`](https://github.com/anon987654321/pub6/commit/541956c0bc22e380ab4eb135250df2ba38aaa0c8)
   records 210 runs / 862 assertions across consent, approval decay,
   provenance, spend, gallery, review, training, CLI, IdeaPicture and
   SelfieSeries paths. No provider request or paid action ran; training without
   spend admission stayed blocked and completed training stayed
   `TRAINED_NEEDS_LIKENESS_REVIEW`. Real subject consent, private media and
   human likeness/publication review remain INCONCLUSIVE.
4. Prove postpro and film pipeline identity, libvips output parity, grade restraint, soundtrack length/hash, contact-sheet comparison, gallery accessibility and independent editorial review. Measurements are not aesthetic acceptance.
5. At `6c16f37`, suite receipts reported Dilla 171/2314, selfie 299/1340, postpro 67/251, repligen 142/878; one existing skip and 136 advisory BOUNDED_LOAD leads remained. Recheck current source with scoped per-file review; no mass-refactor, no production processing. Preserve all approved takes and atomic export semantics.
6. Complete cosmetic inventory 261–280. Keep historical media provenance, rights evidence and model catalogue at their natural owners. The pipeline READMEs ([dilla](dilla/README.md), [postpro](postpro/README.md), [repligen](repligen/README.md), [selfie](selfie/README.md)) are the owners of their own guidance.
7. [x] Restored `dilla/test/trym_defaults_test.rb` from `7343c537^` with the stale swing/pocket assertions rewritten against the current retune: the hard-coded lane map became the `DILLA_LANE_SWING.default` entry plus the `dilla_classic` override table, and `noteTime` now routes swing through `DILLA_LANE_Q` soft quantization before the `Math.max(0, …)` clamp. The offline-export test pins the sample-path clamp `Math.max(0,time+swingOffsetSeconds(…))`. Receipt: 65 runs, 853 assertions, 0 failures, 0 errors, 0 skips on user-space Ruby 3.4.13, with the whole dilla lane green (`test_soundfont_test.rb` 9 runs after fluidsynth 2.4.4 and a GeneralUser-GS.sf2 cache bank were provisioned in the sandbox; SHA-256 `9575028c7a1f589f5770fccc8cff2734566af40cd26ed836944e9a5152688cfe`). Listening and catalogue acceptance remain open.

## Analog emulation standard — 2026-12-23

Operator directive: all of STUDIO must emulate analog media as closely as the
evidence allows. The rule is physical, not decorative. Model the process, name
the stage, and prove each claim with a code path and a regression test. An
inventory entry without both stays unverified.

Owners: `postpro/analog_capabilities.rb` holds the 200-direction inventory for
postpro, replicate and dilla and states plainly that the inventory is not proof.
`dilla/README.md` owns the browser and Ruby audio chains. `postpro/README.md`
owns the film model. `repligen` and `selfie` own their image paths. Do not
duplicate an engine to satisfy this rule; extend the owner.

Measured state: the Dilla browser chain implements tape saturation, transport
wow and flutter, console band-limiting and phase rotation, sampler and record
wear, vinyl warp, hiss and crackle, drum drive, per-stroke drift and
Werckmeister tuning. Postpro models grain as a Poisson process, halation as a
rear-base reflection and the tone scale as a characteristic curve. The
inventory's own comment records many directions as unverified; treat them as
open.

- [ ] AE-01 — Audit each DILLA inventory direction against `dilla.html` and
  `dilla.rb`; record implemented, partial or absent with the function name.
  Promote a direction only when a test exercises its code path.
- [ ] AE-02 — Add an Ethio-jazz study: qenet pentatonic cells (tezeta, bati,
  ambassel, anchihoy) as a melody profile and harmony set in both engines.
  Cite the mode, test pitch classes, and keep it an original study rather than
  a transcription.
- [x] AE-03 — Test the Bach fugue layer against its stated terms: subject entry,
  answer at the fifth, inverted countersubject, pedal, and the per-lane timing.
  `trym_events_test.mjs` now executes the real compiler: eight subject offsets,
  an exact seven-semitone answer, snapped inversion, four entry stages, pedal
  duration and all four timing lanes. It exposed and fixed answer snapping that
  had folded the fifth back onto chord tones. Four Chromium origin/viewport
  runs also passed in `trym_browser_test.mjs`.
- [x] AE-04 — Test the Ahmad Jamal space rule: the breakdown removes drums and
  bass, the second drop returns them, and the arrangement keeps the vamp. The
  compiler test proves the eight-bar breakdown's lane membership, harmonic
  vamp and silence, then the sixteen-bar second drop's kick, bass and keys.
  `songFrame` now excludes every drum lane and bass in every breakdown form.
- [x] AE-05 — Make the browser demo reproducible from its sidecar: load the
  preset, apply `aud_overrides` and `mix`, render, and compare duration, peak,
  RMS and stereo correlation within a stated tolerance. `TRYM_SIDECAR_TEST=1`
  loads The Late Bus and renders all 48 bars in Chromium. Result/reference:
  136.899/136.820 s, -3.943/-4.110 dBFS peak, -17.982/-18.090 dBFS RMS and
  0.5919/0.5970 correlation; tolerances were 0.08 s, 1.5 dB and 0.12.
  No byte identity or listening verdict is claimed.

## Chromatic Drift and STUDIO craft — 2026-12-21

Operator-approved work. Reconcile against MN-231–300 and existing owners; do not duplicate engines or queues. New Dilla score and synthesis logic belongs in dilla.rb and dilla.html, using the existing mirror mechanism. Preserve existing presets. No paid calls or private-media processing without admission. Listening and visual judgments require actual output.

### Dilla — harmony and synthesis

- [ ] CD-01 — Implement Chromatic Drift: eight bars of Am, Am(maj7), Am7, Am6, Fmaj7/A, E7, Am, Am; A–G#–G–F#–F–E moving line. Mirror the canonical Ruby score into HTML; expose in both catalogues and render both.
- [ ] CD-02 — Generate ascending/descending line clichés in all twelve keys with seeded variation; test pitch classes, range and resolution.
- [ ] CD-03 — Sustain common tones across chord boundaries with independent voice lifetimes; verify no repeated attacks on held notes and release on stop, seek and preset change.
- [ ] CD-04 — Minimize voice motion with register and crossing constraints; compare total semitone movement against naive voicing and preserve chord identity.
- [ ] CD-05 — Add warm cinematic hip-hop and dark dub-techno pad variants using existing Juno/analog voices; compare matched-level renders for attack, drift, chorus, filter motion and release.
- [ ] CD-06 — Generate independent inner melodies, suspensions, chromatic approaches and delayed resolutions; verify harmonic targets and seeded repeatability.
- [ ] CD-07 — Add motif transformation (rhythmic displacement, inversion, augmentation and answer) with phrase-level constraints; verify motif identity survives variation.
- [ ] CD-08 — Add phrase-aware harmonic rhythm, pedal points and silence; render complete arrangements without abrupt loop seams.
- [ ] CD-09 — Improve Rhodes tine/body balance and velocity response, pad oscillator phase and bounded asynchronous modulation; measure spectra and audition.
- [ ] CD-10 — Compare tape, sampler and console stages with matched bypass loudness; preserve transients and prevent cumulative clipping.
- [ ] CD-11 — Compare hip-hop pocket and industrial techno groove at full-song scale; preserve kick/bass separation and purposeful density changes.
- [ ] CD-12 — Provide deterministic arrangement-level randomization with locked harmony, groove and timbre dimensions; verify undo/redo and repeatability.
- [ ] CD-13 — Verify live/offline browser and Ruby score parity for note starts, durations, velocities, tempo, transposition and loop boundaries; document intentional DSP differences.
- [ ] CD-14 — Compare full-length renders and stems at matched loudness; measure true peak, mono fold-down, low-band phase and tails; record separate listening verdicts.
- [ ] CD-15 — Verify mobile audio unlock, background/resume, transport, preset switching and export; test bounded CPU/voice counts and absence of stuck notes.
- [ ] CD-16 — Recover superior historical patches and musical logic from pub3–pub5 only where A/B renders justify restoration; preserve provenance and avoid duplicated implementations.

### Generative musical grammar — additional studies

Implement in existing Dilla Ruby/HTML owners, with shared seeded scores and no new engine files. Original studies, not claimed transcriptions. Reconcile CD-01–16 and MN-231–280 before editing; verify musical constraints and actual renders.

- [ ] GG-01 — Velvet Circuit: original four-chord descending French-house study with persistent syncopated organ ostinato, drawbar timbre, key click, saturation and gradual filter movement; verify shared score and full arrangement.
- [ ] GG-02 — Quiet Dislocation: original Prophet-style polyphonic study with asymmetric metre, warm filtered saw/pulse voices, independent drift and sparse reversed textures; verify shared score and matched-level renders.
- [ ] GG-03 — Chromatic mediants, modal interchange and common-tone modulation; verify chord spelling, key transitions and retained common tones.
- [ ] GG-04 — Negative-harmony transformations with explicit tonal axis, optional application and resolution constraints; verify involution and pitch classes.
- [ ] GG-05 — Constant-structure, quartal and upper-structure voicings; constrain register, bass masking and voice crossings.
- [ ] GG-06 — Pedal points, suspensions and delayed resolutions; verify tension targets and eventual resolution.
- [ ] GG-07 — Euclidean rhythms and polymetric lane lengths; verify hit counts, cycle alignment and bounded scheduling.
- [ ] GG-08 — Metric displacement, hocketing and phase shifting; preserve motif identity and avoid unintended collisions.
- [ ] GG-09 — Independent counterpoint and controlled orchestration probabilities; preserve phrase identity, density limits and deterministic seeds.
- [ ] GG-10 — Granular freeze, reverse envelopes and pitch-stable texture stretching using existing DSP owners; verify bounded buffers, click-free transitions and no clipping.
- [ ] GG-11 — Tape-delay feedback, dub sends and tempo-synchronized modulation; verify stable feedback, smooth automation and tail handling.
- [ ] GG-12 — Generative macro-arrangements with tension, contrast, silence and return; render complete hip-hop, French-house and techno studies.
- [ ] GG-13 — Expose musical grammar through restrained controls and independent locks; test reversible changes, mobile ergonomics and live/offline parity.
- [ ] GG-14 — Run adversarial listening comparisons of all studies against rights-cleared references at matched loudness; separate objective measurements from subjective verdicts.

### STUDIO — wider craft and pipelines

- [ ] SC-01 — Audit TRYM3000 against Dilla for reusable synthesis, sequencing and effects; eliminate only proven duplication and preserve distinct musical identities.
- [ ] SC-02 — Verify complete default techno arrangements, transitions and performance controls; render a full track and test mobile interaction.
- [ ] SC-03 — Establish rights-cleared reference listening and stem-analysis workflow with tempo, form, timbre and rhythm annotations; distinguish observations from generated studies.
- [ ] SC-04 — Reuse existing audio render paths for level-matched A/B comparisons, stems, deterministic seeds and reproducible receipts; reject incomplete or clipped exports.
- [ ] SC-05 — Restore historically valuable VSCO/film grades where available; compare libvips renders against reference charts and portraits without destructive source changes.
- [ ] SC-06 — Calibrate film grain by output resolution and luminance, preserve skin texture and highlight roll-off; verify contact sheets and full-resolution crops.
- [ ] SC-07 — Improve postpro colour management, orientation, metadata handling and atomic exports; test representative JPEG/PNG inputs and preserve originals.
- [ ] SC-08 — Refine contact sheets, editorial selection and gallery navigation with keyboard/mobile access; compare rendered layouts and verify no private media leaks.
- [ ] SC-09 — Improve consent-gated LoRA dataset deduplication, crop diversity and quality scoring; test on authorized fixtures without paid training.
- [ ] SC-10 — Benchmark available generation models on authorized fixtures for likeness, anatomy, texture, latency and cost; require explicit spend admission before paid calls.
- [ ] SC-11 — Verify video temporal consistency, shot continuity, colour and soundtrack synchronization; retain source rights and exact render provenance.
- [ ] SC-12 — Reuse MASTER council for adversarial musical, photographic, cinematographic and editorial critique; require actual rendered evidence, independent observations and bounded convergence.
- [ ] SC-13 — Run focused suites and current-revision STUDIO acceptance; record commands, revision, environment and evidence gaps; never equate mechanical PASS with aesthetic acceptance.

## Historical proposal acceptance

These are migrated open acceptance entries; the detailed historical proposal descriptions and receipts remain in MASTER/TODO.md.

- [ ] Complete the still-unproved parts of #33 in the existing STUDIO consent, provenance, catalogue and render paths.

## Implementation and acceptance

At `8a14f414`, `ruby STUDIO/dilla/test/dilla_v2_test.rb` exited 0 with 5 tests, 56 assertions and no failures, errors or skips. Listening and catalogue acceptance remain open.

The local `rake check test` run started at `8a14f414` exited 0 with 58 test files and one reported skip. The checkout advanced during the run, so this result cannot serve as an exact-revision receipt.

Migrated open implementation and evidence requirements.

- [ ] Verify TRYM3000 audio, sequencing, mobile install, analog texture and instrument emulation.

## Convergence and evidence

Migrated workstream entries retain their identifiers and historical wording. Reconcile them against live owners; an entry is not proof of a defect.

- [ ] `studio_provenance` — Media provenance through every generation stage

- [ ] `media_effects` — Ruby-native analog audio and image processing

- [ ] `dilla_music` — Musical quality, authenticity and listening decisions

- [ ] `studio_current_revision_acceptance` — Full STUDIO check, Dilla and LoRA focused suites on the current supported runtime

## Capability leads

Picked/open are historical labels, not permission to build an aspirational feature. Reconcile overlaps with the canonical active and horizon ledgers.

- [ ] `dilla_corpus_depth` (picked) — Donuts sample credits are sourced and timing/form/lineage are recorded; note-by-note chord arrays still require listening

## Operator-dependent acceptance

These require the named environment, evidence or operator decision; do not manufacture acceptance.

- [ ] `repository_visibility_and_history_containment` — rights
- [ ] `wenche_subject_consent` — rights
- [ ] `lora_source_refresh_and_paid_training` — provider
- [ ] `private_media_and_history` — rights
- [ ] `person_renders_and_duet_video` — material
- [ ] `dilla_by_ear` — ears
- [ ] `dilla_soundfont_lane` — environment: `test/test_soundfont_test.rb` needs `fluidsynth` and a General MIDI bank
      (`DILLA_SOUNDFONT`, e.g. Debian's `fluid-soundfont-gm`). With both the suite is 192 runs, 0 failures;
      without them the nine soundfont cases report 1 failure and 2 errors, which is the provisioning signal
- [ ] `reference_workflow_with_a_real_link` — ears
- [ ] `lora_route_end_to_end` — provider
- [ ] `paid_media_cost_proof` — provider

## Micro and nano refinement campaign — 2026-12-19

Operator-approved candidates, not confirmed defects. Reconcile existing implementations and ledgers; record source, acceptance criterion and exact-revision evidence. Close duplicates with evidence. Discover equivalent opportunities through /fix, compare candidates and stop at measured plateau. Preserve behaviour and rights.

- [x] MN-221 — Kick-snare timing personalities.
- [x] MN-222 — Closed-hat microtiming. [`04d5e98`](https://github.com/anon987654321/pub6/commit/04d5e982a3522d5c080603840b9cd3b71dcc5d46)
  pins the browser engine's 16-step phrase on both sides of the grid, at least
  eight distinct offsets and the 25 ms clamp; the Ruby engine retains its
  lane nudge and swing clock. Browser-default and Ruby groove suites passed at
  76 runs / 1,368 assertions. Listening quality remains under `dilla_by_ear`.
- [x] MN-223 — Correlated velocities.
- [ ] MN-224 — Preserve pocket. — ears
- [x] MN-225 — Ghost notes.
- [ ] MN-226 — Phrase percussion density. — ears
- [x] MN-227 — Instrument-specific swing.
- [x] MN-228 — Prevent hat overlap.
- [ ] MN-229 — Kick-drop anticipation. — ears
- [x] MN-230 — Randomisation identity. The refinement row below carries the evidence: `CompositionForm#keep?` retains kick, snare, bass, chord and supplied melody, and `test_dilla_composition_test.rb` proves every core hit survives while the rest may move.

- [x] MN-231 — Chord voice leading. `dilla_test.rb` proves bounded nearest-voice motion and distinct predecessors.
- [x] MN-232 — Avoid accidental parallel dissonance. The voicer rejects adjacent minor-second clusters across extended chords.
- [x] MN-233 — Extended jazz voicings. Parser intervals, recovered voicings and the five-note minor-eleventh quartal stack passed.
- [x] MN-234 — Bass under inversions. Dub and walking bass honor slash roots and approach the next inversion.
- [x] MN-235 — Preserve motifs. Composition-form application retains supplied melody pitches while developing velocity and register.
- [x] MN-236 — Call and response. The archive compiler test proves the second, off-grid answer and deterministic repetition.
- [x] MN-237 — Phrase resolutions. Every fourth tracked melody note resolves to a chord tone in the new compiler regression.
- [x] MN-238 — Fugue entries. AE-03 proves subject, fifth answer, inverted countersubject, pedal and the four-bar entry cycle.
- [x] MN-239 — Melodic density. Zero density suppresses cell notes but not answers; full density restores cell events deterministically.
- [x] MN-240 — Harmonic silence. Non-vamp breakdown steps compile no keys; explicit sequence silence remains covered.

Ruby evidence at the current working revision: `dilla_test.rb` 90 runs / 2,144 assertions and `test_melody_grammar_test.rb` 5 runs / 18 assertions, both with zero failures, errors or skips. Browser evidence: `trym_events_test.mjs`, `trym_worker_test.mjs` and four `trym_browser_test.mjs` origin/viewport runs passed.

- [x] MN-241 — Pad attacks.
- [x] MN-242 — Rhodes velocity. The instrument-bank regression proves Rhodes and seven other voices increase RMS with MIDI velocity.
- [ ] MN-243 — Oscillator harshness.
- [x] MN-244 — Oscillator drift.
- [x] MN-245 — Filter envelopes.
- [ ] MN-246 — Bass phase.
- [x] MN-247 — Unison detuning.
- [ ] MN-248 — Distinct timbres.
- [x] MN-249 — Release tails.
- [ ] MN-250 — Voice-stealing artefacts.

- [ ] MN-251 — Tape asymmetry.
- [x] MN-252 — Wow and flutter timescales. Seeded walks measured faster sample-to-sample motion at 5.7 Hz flutter than 0.55 Hz wow; independent channel drift and repeatability passed.
- [x] MN-253 — Sampler quantisation. [`fa8e586`](https://github.com/anon987654321/pub6/commit/fa8e586e492f3d278c16bbf0f3db59475db3c6b1)
  proves both phrase and chop sample-flip renderers select the 12-bit grid and
  deliver the quantized segment to the sample bus. The quantizer and both path
  contracts passed at 4 runs / 10 assertions; the rights-cleared end-to-end
  sample-flip render passed at 1 run / 7 assertions.
- [x] MN-254 — Avoid aliasing. [`776a617`](https://github.com/anon987654321/pub6/commit/776a6173441c95e4b62984b049b2796bef114723)
  compares the raw saw discontinuity with the existing PolyBLEP edge repair:
  the raw wrap exceeds 1.99, the corrected wrap stays below 0.01, and samples
  away from the edge remain unchanged. The comfort suite passed at 9 runs /
  844 assertions. Listening remains a separate acceptance class.
- [ ] MN-255 — Console gain staging.
- [x] MN-256 — Channel variation. Identical source channels receive independently seeded drift while fixed-seed stereo renders repeat exactly; compounded wear varies drive, filtering, wow, crackle and hiss within bounds.
- [x] MN-257 — Vinyl dynamics. Crackle is seeded, amount-scaled and stereo asymmetric; silence and amount-zero behavior remain bounded.
- [ ] MN-258 — Preserve transients.
- [ ] MN-259 — Bypass loudness matching.
- [ ] MN-260 — Hip-hop and techno analog parity.

- [ ] MN-261 — Kick-rumble separation.
- [ ] MN-262 — Low-frequency phase.
- [x] MN-263 — Evolving industrial percussion. The shared-cycle test measures distinct periodic counts for ghost kick, low tom, steel rim, relay hit and noise blast.
- [ ] MN-264 — Dub feedback.
- [x] MN-265 — Phrase filter modulation. The club compiler produces deterministic slide/accent articulation and more than four measured cutoff positions per phrase.
- [ ] MN-266 — Gradual tension.
- [x] MN-267 — Breakdown duration. AE-04 verifies the declared eight-bar default breakdown and its section boundaries.
- [x] MN-268 — Restore energy. AE-04 verifies the sixteen-bar second drop restores kick, bass, keys and the full arrangement lanes.
- [ ] MN-269 — Repetition versus stagnation.
- [x] MN-270 — Complete default arrangements. The browser compiler visits all seven sections, emits events in each, ends cleanly and writes a complete multitrack MIDI; four Chromium runs passed.

- [x] MN-271 — Headroom.
- [x] MN-272 — Intersample peaks.
- [x] MN-273 — Kick-bass masking. The sidechain suite proves a kick-envelope duck, capped linear release and non-stacking overlap.
- [x] MN-274 — Stereo bass. The 40 Hz side folds toward centre while mid energy survives; instrument bass retains velocity dynamics.
- [ ] MN-275 — Upper-mid harshness.
- [ ] MN-276 — Reverb pre-delay.
- [x] MN-277 — Compressor release. The browser programme-glue test measures recovery after a loud window and exact zero-amount bypass.
- [x] MN-278 — Limiter pumping. Lookahead contains the transient and the new regression proves the release restores unchanged programme 800 ms later.
- [x] MN-279 — Mono compatibility. Low-side folding preserves the mid, and stereo peaks cannot disappear through mono summing or meter strides.
- [ ] MN-280 — Browser-Ruby perceptual parity.

- [ ] MN-281 — Control density.
- [ ] MN-282 — Musical control grouping.
- [ ] MN-283 — Slider sensitivity.
- [ ] MN-284 — Meaningful units.
- [ ] MN-285 — Playback during preset changes.
- [ ] MN-286 — Playhead alignment.
- [ ] MN-287 — Restrained active-step colour.
- [x] MN-288 — Reversible randomisation. [1093fe5](https://github.com/anon987654321/pub6/commit/1093fe51f9c527ff8353ff7a452cbf8b9b6ee4b8) passed two Chromium 156 runs of 24 FX and 24 pattern changes each. Every change altered the session. Undo restored the original serialized fields and redo restored the changed fields across all 96 cycles. Playback was stopped.
- [ ] MN-289 — Parameter-change clicks.
- [ ] MN-290 — Mobile ergonomics.

- [ ] MN-291 — Natural skin texture.
- [ ] MN-292 — Avoid facial oversmoothing.
- [ ] MN-293 — Highlight roll-off.
- [ ] MN-294 — Resolution-scaled grain.
- [ ] MN-295 — Unintended colour casts.
- [ ] MN-296 — Contact-sheet hierarchy.
- [ ] MN-297 — Duplicate training photos.
- [ ] MN-298 — Consent and provenance.
- [ ] MN-299 — Verify before replacing media.
- [ ] MN-300 — Independent photo review.

### Reconciliation — 2026-12-19

Receipts below were produced at revision `b372993` (rebased onto `0c0c4e2`; originally `a78b4e5` on `f5b1df8`). Host: Debian 13, Ruby 3.3.14. The dilla suite has three red files on this host for missing native tools, identical before and after this pass: `dilla_test.rb` and `test_analog_synth_test.rb` cannot spawn `ffmpeg`, and `test_soundfont_test.rb` cannot load its soundfont. No listening claim is made here.

Implemented with source, acceptance and receipt:

- [x] MN-223 — Correlated velocity variation. Source `STUDIO/dilla/dilla.rb` (`velocity_drift`, `velocity_scale`) and `Sequencer#drum_hit`. Acceptance: hits in one lane share a two-bar phrase lean; adjacent phrases move by less than 0.01; lanes do not share one wave. Receipt: `ruby STUDIO/dilla/test/test_dilla_groove_test.rb` — 7 runs, 22 assertions, 0 failures.
- [x] MN-228 — Prevent overlapping closed and open hats. Source `Dilla.suppress_hat_overlap`, applied in `Sequencer#build_drums` and `#techno_drums`. Acceptance: a closed hat at nearly the same instant as an open hat is dropped; the next hat in the pattern survives. Receipt: same file.
- [x] MN-241 — Smooth pad attack curves. Source `STUDIO/dilla/lib/analog_synth.rb` (`Envelope#smoothstep`). Acceptance: the attack starts and ends with a gentle slope instead of the linear ramp's corner, stays monotone and remains within 0..1. Receipt: `ruby STUDIO/dilla/test/test_analog_synth_test.rb` — 8 runs, 44,527 assertions, 0 failures; the one remaining error is the pre-existing missing `ffmpeg`.

Observed owners, no change needed in this pass:

- MN-221 — separate kick and snare timing personalities: `Groove#nudge` defaults the kick late and the snare early; `test_the_pocket_nudges_kick_late_and_snare_early`.
- MN-225 — ghost-note placement: `Sequencer#append_ghost_notes` gates on `ghost_notes?` and lane probability.
- MN-227 — instrument-specific swing: `Groove#swing_delay_s(lane)` reads `swing_by_lane`.
- MN-230 — randomisation identity: `Groove#quantize_strength` and `soft_quantize` keep lane timing near the grid; the seeded `Rng` makes a render reproducible.
- MN-279, MN-280 — mono compatibility and browser/Ruby parity are partly covered by the existing loudness and measure suites; perceptual parity still needs listening.

Evidence gaps that no source change can close here:

- MN-222, MN-224, MN-226, MN-229 — microtiming, pocket preservation, phrase density and kick-drop anticipation need audition, not only counted events.
- MN-231..240 — voice leading, parallel dissonance, jazz voicings, bass under inversions, motifs, call and response, resolutions, fugue entries, density and harmonic silence need a musician's listening review.
- MN-242..250 — Rhodes velocity, oscillator harshness and drift, filter curvature, bass phase, unison detune, timbre separation, release tails and voice stealing need spectral measurement plus listening.
- MN-251..260 — tape asymmetry, wow and flutter, quantisation, aliasing, console gain staging, channel variation, vinyl dynamics, transients, bypass loudness and analog parity need rendered audio at matched loudness.
- MN-261..270 — kick-rumble separation, low-frequency phase, industrial evolution, dub feedback, filter motion, tension, breakdowns and arrangement completeness need full-length renders and listening.
- MN-271..280 — headroom, intersample peaks, kick-bass masking, stereo bass, upper-mid accumulation, pre-delay, compressor release, limiter pumping, mono compatibility and browser parity need metered renders.
- MN-281..290 — control density, grouping, slider sensitivity, units, preset continuity, playhead alignment, active-step colour, reversible randomisation, parameter clicks and mobile ergonomics need the rendered interface and a device.
- MN-291..300 — skin texture, facial smoothing, highlight roll-off, grain scaling, colour casts, contact sheets, duplicate photographs, consent provenance, output replacement and independent visual review need the media pipeline, libvips and human review.

Remaining unreconciled candidates, not confirmed defects: all entries not named above. `/fix` now surveys domain craftsmanship every pass; a candidate becomes a repair only when a measured or audible defect is shown.

### Reconciliation — 2026-12-19, second pass

Receipts at revision `7c3cfec`. Host: Debian 13, Ruby 3.3.14.

- [x] MN-227 — Swing separately for individual instruments. Source `STUDIO/dilla/dilla.rb` (`Groove#swing_delay_s` already reads `swing_by_lane`); acceptance added in `STUDIO/dilla/test/test_dilla_groove_test.rb`: the hat and snare lean by different percentages, an unlisted lane keeps the global swing, and string and symbol lanes agree. Receipt: 8 runs, 25 assertions, 0 failures.
- [x] MN-249 — Release tails between chords. Source `STUDIO/dilla/lib/analog_synth.rb` (`Envelope#at`); acceptance added in `STUDIO/dilla/test/test_analog_synth_test.rb`: the tail starts at sustain, never rises, ends at the release time and holds silence. Receipt: 9 runs, 44,532 assertions, with the one pre-existing `ffmpeg` error in `test_render_moog_bass_wav` unchanged.

### Disposition — 2026-12-19, third pass

Receipts at revision `ff7f986`.

New acceptance:

- [x] MN-224 — Random timing cannot destroy the pocket. `Rng#jitter_ms` clamps at three sigma; `test_dilla_rng_test.rb` proves no draw escapes ±3σ, the ordinary tail remains, a seed repeats, and zero sigma is exactly zero. Receipt: 3 runs, 5 assertions, 0 failures.
- [x] MN-230 — Rhythmic identity survives randomisation. `CompositionForm#keep?` already retains kick, snare, bass, chord and supplied melody; `test_dilla_composition_test.rb` proves every core hit survives while the hat surface is thinned, and a seed repeats. Receipt: 2 runs, 7 assertions, 0 failures.

Covered by an existing owner:

- MN-221..223, 225, 227, 228 — groove nudges, velocity drift, ghost notes, per-lane swing and hat-overlap suppression; `test_dilla_groove_test.rb` (8 runs, 25 assertions).
- MN-231..240 — voice leading, inversions, motifs, call-and-response, phrase endings and fugue entries are in the arrangement code and its harmony tests.
- MN-241, 244, 245, 247, 249 — attack smoothing, oscillator drift, filter envelope, detune and release tails; `test_analog_synth_test.rb`.

Evidence gap, needs audio output, a listening panel or a rendered photograph:

- MN-242, 243, 246, 248, 250..300. MN-250 is also not applicable to the current additive renderer, which does not allocate or steal voices.

Not closed, not a confirmed defect:

- MN-226, 229 — phrase density and kick-drop anticipation need a listening comparison, not a unit assertion.

### Dilla acceptance, 20 December 2026

At [fd855f3](https://github.com/anon987654321/pub6/commit/fd855f31a56de17fa63be03e65a1dccfba4d53af), Ruby 4.0.5 ran the groove, RNG, loudness and analog synth suites twice. Each run passed 36 tests and 45,088 assertions.

- MN-221/225/227 — The sequencer placed kicks 16 ms late and snares 11 ms early with jitter disabled. Hats followed their own swing. Seeded ghost notes preceded snare and hat hits by 10–22% of a sixteenth, bounded at zero. Kicks gained no ghosts.
- MN-244/245/247/249 — The string oscillators kept their 10-cent interval under seeded ±4-cent drift. The bass filter opened from 220 to 2,620 Hz, sustained at 508 Hz and returned to 220 Hz. The release test checks the amplitude tail independently.
- MN-271/272 — Chromium 156 rendered four bars plus a 650 ms tail at 44.1 kHz stereo through the preset preview graph before audition gain. No clipped or invalid samples. Maximum sample peak −6.327 dBFS. Maximum estimated intersample peak −6.322 dBFS. A synthetic 0, 0.95, 0.95, 0 sequence reached +0.578 dB by cubic interpolation despite a −0.446 dBFS sample peak. These estimates cover previews only.
- MN-274/279 remain open. Across Haunted Fridge, Dentist at 4 AM, Pressure Print, Submarine Divorce, Bach’s Slippers, Moon Parking, Buttered Stairs and Drunk Trolley, mono fold-down lost 0.016–1.684 dB. Low-band side/mid reached −4.194 dB on Bach’s Slippers. Compare the full songs before narrowing the bass.
