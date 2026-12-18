# STUDIO /fix — second pass

Head under review: `c445d87` (the first pass, landed on `main` as `c445d87`).
Lane: Debian sandbox, off-host. Ruby 3.3.14, ffmpeg 7.1.6, ruby-vips 2.3.0 against libvips 8.16.1, node 24.22.3. No render was uploaded, no training ran, no provider was called.

Method: `bin/master fix STUDIO` needs a model gate, and no relay directory exists in this session, so the repair path ran manually under OPERATOR.md ("manual repair from a hosted agent"). No relay request was written; no model was called.

## Measurement before the pass

```text
check STUDIO: INCONCLUSIVE, 0 findings; 217 measured, 29 unmeasured (16 binary, 13 oversized)
check MASTER: PASS, 0 findings; 207 measured, 34 intentional fixtures
doctor: root_boundary PASS; private_subject_index PASS; private_subject_history INCONCLUSIVE (shallow clone)
rake -f repligen/Rakefile check: PASS
suite: 59 files, 767 runs, 0 failures, 0 errors, 2 skips
```

## Detector gap

`ruby -w -c` over every tracked STUDIO source reported thirteen parse-time warnings across eight files. `check STUDIO` reported none. The scanners do not measure dead assignments or `case` indentation, so these survived two prior passes and every gate above.

## Findings and repairs

1. `dilla/dilla.rb:1349` — `feel = @progress["feel"] || {}` dead; the other branches read the same key directly (1521, 1623). Removed.
2. `dilla/dilla.rb:1847` — `pinc = inc * ratio` dead. Removing it left the enclosing `inc` parameter unused, so `tone_partial_sum` lost the parameter and its one caller stopped passing it. No arithmetic changed: the phase still advances by `inc` in `render_tone`.
3. `dilla/dilla.rb:2518` — `base = { 0 => 65.41 }` dead. Removed.
4. `dilla/dilla.rb:2659` — `crackle = @rig.dig("vinyl", "crackle")` dead read. Three rigs declare the key (`dilla_night` 0.5, `basement` 0.3, `dub_stairs` 0.6) and the spike amplitude is fixed, so a rig's crackle value changes nothing. Removing the read changes no sample. Scaling the spikes to the rig value would change the reference take, and sound cannot be accepted without listening, so the gap is recorded in a comment rather than silently "fixed". Lead: wire `vinyl.crackle` behind a listening check.
5. `dilla/dilla.rb:3341` — `pack_buf = Array.new(2)` dead. Removed.
6. `dilla/dilla.rb:3888` — `theory_keys = theory.fetch("keys")` dead; the key is fetched where it is used (679, 681, 1498, 1564). Removed.
7. `dilla/lib/als.rb:165` — `loop_node` dead query; the loop bounds come from `LoopStart`/`LoopEnd` attributes. Removed.
8. `postpro/lib/launch.rb:172` — `total_processed` dead, and the adjacent `return unless …` with an indented body read as a mistake. Rewritten as a one-line `if` with identical control flow: the tip logs only when Replicate is present and variations were written.
9. `postpro/lib/quality_analyzer.rb:75` — `a1, b1, a2, b2` destructured but unused: CIEDE2000 needs L, C and h only. Renamed with `_`; no arithmetic touched.
10. `postpro/lib/quality_analyzer.rb:86` — `t` and `rotation_c` unused by the caller; renamed with `_`. `rotation_t`, the term the formula actually uses, is untouched.
11. `postpro/lib/vocab_check.rb:28` — `camera_ready` dead local; the method's return value was never read. The call stays for its `notes` side effect.
12. `selfie/apparatus.rb:202` — `height` dead; `steps` now reads `size.first`.
13. `selfie/validate.rb:425` — `replicate = TRAINING_STANDARD.fetch("replicate")` dead. Removed.
14. `selfie/lora.rb:909-918` — `when` clauses sat at seventeen spaces under a `case` at eight, and the `end` matched the `when` column; Ruby warned on every load. Realigned to ten and eight.

## Recorded, not repaired

- `repligen/client.rb:1078-1079` — the `class` and `module` `end`s sit one level deeper than their openers, and the whole body from line 19 is drifted two spaces (forty-five methods at six spaces under a `class` at two). A two-line fix silences the warning and leaves the drift; the correct fix is a whitespace-only re-indent of roughly 1,050 lines. Deferred as its own commit rather than folded into a behaviour commit.
- MASTER's own suite cannot run in this lane: `sass-embedded` is absent, which MASTER/AGENTS.md already documents.

## Proposed, not added

A `check` contract running `ruby -w -c` over tracked sources and failing on warnings would have caught all fourteen. It is not added because it first needs the `client.rb` re-indent; adding it now would need a path exclusion, which encodes the drift as permanent.

## Gates after repair

```text
rake -f repligen/Rakefile check: PASS
doctor: root_boundary PASS; private_subject_index PASS
check MASTER: PASS, 0 findings; 207 measured
check STUDIO: INCONCLUSIVE, 0 findings; 217 measured, 29 unmeasured
suite: 59 files, 767 runs, 0 failures, 0 errors, 2 skips
```

Publication: the repository ruleset "Disallow branch creation" (29833241) refuses every branch push, so the pull-request route that MAIN_PUBLICATION_AUTHORITY assigns this seat is closed. The operator directed direct publication to `main`; this ledger records the exception rather than hiding it.
