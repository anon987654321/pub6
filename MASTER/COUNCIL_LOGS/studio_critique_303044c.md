# MASTER /fix council critique — STUDIO

Date: 2026-12-18
Main model: this session's own LLM (OpenHands agent), seated as relay:openhands. Every seat answered on that one model, so distinct_models is 1: the roster is advisory, its agreement is not independent evidence, and no ballot here closes a consequential repair.
Constitution: v1.6.12, Git blob 9dadd3672ba2cfc10c694fb6c6c8a2a9c8314b09, SHA-256 945062e5d8c08e44412964dafda509b499ecb9f8aa706eec39d8782ee425d810, 1,053 lines, read before work.
Head under review: 303044c, plus the working tree this session left.
Lane: Debian 13 sandbox, off-host. Ruby 3.3.14, ffmpeg 7.1.6, ffprobe, ruby-vips 2.3.0 against libvips 8.16.1, node 24.22.3, zip 3.0; yt-dlp and fluidsynth absent and optional in the doctor. No render was uploaded, no training ran, no provider was called (`provider_calls: 0`).
Publication: MAIN_PUBLICATION_AUTHORITY keeps this seat on the pull-request route, and the repository ruleset "Disallow branch creation" (29833241, `~ALL`, no bypass actors) refuses every branch push, so that route was closed. The operator directed direct publication to main and supplied the credential; this ledger records the exception rather than hiding it. The commit is ad5ea66 on top of 169afe7.

This ledger lives in `MASTER/COUNCIL_LOGS/` because STUDIO's own root boundary admits exactly four owners and two root files (`ROOT_OWNERS`, `ROOT_FILES` in `STUDIO/repligen/doctor.rb`). A `STUDIO/COUNCIL_LOGS/` directory would be the fifth entry that the very check repaired below refuses.

## Task presented to every seat

```text
MASTER council critique — STUDIO

Frame: single-model advisory roster critique over the STUDIO owner tree. Personas advise; the mission lead owns admission; reviewers never write. Label every finding by area, name one specific problem and the concrete change that solves it, in at most 60 words, and say "not applicable" when a seat has no grounded finding. Never claim a test, scan or render you did not observe; label speculation as speculation.

Tree under review (verified at 303044c): STUDIO holds four pipelines — dilla (beat engine, 7 Ruby files, 7,543 lines), postpro (film and photo grading, 48 files, 10,496 lines), repligen (generation, 14 files, 3,741 lines) and selfie (LoRA portraits and promos, 25 files, 10,021 lines) — with 58 test files and the shared minitest helper beneath them. STUDIO/TODO.md is the only tracked root file; there is no STUDIO/README.md. The tree's own gates are `rake -f repligen/Rakefile check`, `ruby repligen/bin/studio doctor`, and the per-file Minitest suites.

Scope areas: the root boundary and what was tracked inside it; the default promo and apparatus path, which spends before it validates; the dilla reference-take policy and the file it names; the gallery surface, including the orphaned root copy and the manifest wording; pointers and recorded status in TODO.md; subtraction at the STUDIO root.

Constraints: cite areas by name; one specific problem plus a concrete change per finding; say "not applicable" when a persona has no grounded finding; never claim a test, scan or render you did not observe; label speculation as speculation. At most 60 words per finding.
```

## Gates measured

Before the critique, at 303044c:

```text
master0: INCONCLUSIVE 0 findings; 241 measured, 70 unmeasured (53 binary, 17 oversized), 0 intentional fixtures
rake -f repligen/Rakefile check: FAIL — STUDIO root boundary failed: Invalid or missing entries: ; unexpected tracked entries: __TMP_SOURCE
doctor: root_boundary FAIL: Invalid or missing entries: ; unexpected tracked entries: __TMP_SOURCE
doctor: private_subject_index BLOCKED: 62 subject-private path(s) are tracked in the current index
doctor: private_subject_history INCONCLUSIVE: Local repository is shallow; reachable Git history is incomplete
doctor: provider_credentials INCONCLUSIVE; lora_batch INCONCLUSIVE: 2 declared subject profile(s) missing
suite: 59 files, 763 runs, 7,328 assertions, 0 failures, 0 errors, 2 skips
```

The MASTER row measured the same day is `check MASTER`: PASS, 0 findings, 206 measured, 0 unmeasured, 34 intentional fixtures.

The two skips are `repligen/test/particle_logo_test.rb` (1) and `selfie/test/lora_craft_test.rb` (1, private subject tree absent). `ffmpeg`, `ffprobe`, `node` and `zip` were present, so no test skipped for a missing executable.

## Council

Architect — ownership at the root

Area: ownership. STUDIO's root admits exactly four owners, yet a fifth directory sat tracked there: `__TMP_SOURCE`, 62 files, 22.3 MB. The boundary check named it and nothing else did. Change: keep four owners, untrack the tree, and put the ignore rule in the root `.gitignore` beside the other private-data rules. Landed.

Security — private media in a public repository

Area: privacy. `git ls-tree` lists 40 photographs of three subjects, three consent records, their rights evidence and ledgers, and a 12.4 MB LoRA weight under `STUDIO/__TMP_SOURCE`. The tree's own 2026-11-24 approval names final renders and specific files; these staging copies are not among them. Change: untrack all 62 by name. Landed.

Maintainer — the approval and the index

Area: recorded status. The Privacy section said the approved 29 sources, captioned dataset, consent and evidence records, weight manifest, contact sheets and gallery manifest "are tracked in this tree". The index carries none of them: `STUDIO/selfie/lora/` holds eight documentation and configuration files, and `selfies/manifest.js` is ignored. Change: separate the approval from what is tracked today. Landed.

Skeptic — the take that is not there

Area: truthfulness. `dilla/README.md` called `dilla.wav` "the only audio file tracked in the repository" and "committed at `STUDIO/dilla/dilla.wav`". `git ls-files` finds no such file and 14 audio files, none of them the take. `PromoPiece` and `Apparatus` default to that absent path. Change: say no take is committed and name the command that builds one. Landed.

Theo de Raadt — proof class

Area: proof. Untracking is not erasure: the 62 blobs remain in 303044c's history and on the remote. This session removed them from the index only, and a shallow clone cannot scan history. Change: record the residue here and leave the rewrite to the operator; do not report the privacy finding as closed. Landed as this entry.

Reliability — spend before validation

Area: failure modes. `PromoPiece#run` developed a paid still and filmed four clips, then `Promo` refused the missing bed; `Apparatus#run` rendered five 1080x1920 pieces before `envelope_cut` read the audio. On this checkout, which has no `dilla.wav`, the default path fails after the spend. Change: refuse a missing bed at the top of both methods. Landed.

QA Engineer — the test that froze the order

Area: tests. `test_a_subject_without_a_still_renders_one_first` asserted `series.run_count == 1` before "audio not found", so the wasteful order was the contract. Change: split it — a missing bed asserts `run_count` 0, and a second test proves a still is still developed when the bed exists. Landed.

Maintainer — a dead pointer

Area: recorded status. `STUDIO/TODO.md` item 6 linked `[STUDIO README](README.md)`; `git ls-files STUDIO` shows `TODO.md` alone at that root. Change: point at the four pipeline READMEs that own their guidance. Landed.

Ruthless Editor — the manifest sentence

Area: prose truth. `selfie/README.md` said "The committed renders and `selfies/manifest.js` are static and need no gate". The manifest is generated by `selfies_gallery.rb` and ignored by Git; no render is committed beside it. Change: name the three static assets and say the manifest is generated and ignored. Landed.

Pragmatist — the silent dot

Area: configuration. `Dilla.default_render_directory` rescued `StandardError` to `"."`, so the inside-the-checkout refusal became a wizard default pointing into the checkout and nothing said so. Change: translate the refusal to `UsageError`; the wizard prints why and exits 2. Landed.

Data Steward — a comment the rules deny

Area: data policy. The `.gitignore` block said "The captioned dataset/ is the reviewed training set and is tracked", then ignored `STUDIO/selfie/lora/*/dataset/`. No dataset is tracked, so the comment promised a policy the rules refuse. Change: delete the sentence; the rules speak alone. Landed.

J Dilla Theorist — canon that cannot be re-measured

Area: canon record. The 2026-11-24 verdict table describes "the audio a checkout actually carries", but a checkout carries no take, so the six PASS rows cannot be re-measured by the next session. Change: name the build command beside the table as the way to obtain what it measured. Landed.

Photographer — apparatus claims

Area: capture. `APPARATUS.md` verifies where it can be checked here: `dual_slit`, `depth_warp` and `chronophoto` exist in `apparatus.rb`, and `depth.rb` returns quietly when the ONNX graph is absent, warning once, as documented. Not applicable: no grounded finding.

Colourist — the house LUT

Area: colour. `house.cube` is `LUT_3D_SIZE 17`, 4,913 lattice points, 132,713 bytes, exactly as `APPARATUS.md` records, and `effects_finish.rb` orders halation before `film_curve`. Not applicable: no grounded finding.

Sound Engineer — the bed

Area: sound. `Promo` refuses a cut longer than the bed and the bed is the only audio the piece carries; the new refusal now precedes every render in both pipelines. Not applicable beyond the Reliability finding.

W3C WCAG — access

Area: access. The live gallery carries a skip link, a `focus-visible` rule and `prefers-reduced-motion`, and `selfies_gallery_test.rb` pins the trio. The deleted root copy was the older markup. Not applicable: no grounded finding.

Donella Meadows — leverage

Area: systems. The cheapest correct lever was the index, not the code: one ignore rule and 62 untracks turned a red boundary green. Recorded so the next session adds no fifth owner to satisfy a check. Not applicable beyond that.

Seats that returned not applicable, with what they were shown: William Strunk Jr. and E. B. White (the README paragraphs this session touched), Robert Bringhurst (the gallery's type scale), Josef Albers (the gallery's token palette), Edward Tufte (the canon table), Don Norman and Steve Krug (the wizard's prompts), Claude Shannon (the subprocess timeouts), Flying Lotus Production Lens, Madlib Production Lens and Sound Designer (no audio was rendered or judged here).

## Selections landed

- Architect, Security, Data Steward: `STUDIO/__TMP_SOURCE/` is ignored from the root `.gitignore` and all 62 tracked files are removed from the index by name; the tree's own `.gitignore` stays on disk, untracked, so a copy carries the rule. `git status` shows 62 deletions and no untracked private file.
- Reliability: `PromoPiece#run` and `Apparatus#run` refuse a missing bed before any still, clip or piece is made, with one message: `audio not found: <path>; build STUDIO/dilla/dilla.wav first`.
- QA Engineer: `promo_piece_test.rb` now proves `run_count` 0 on a missing bed and, separately, that a still is developed once the bed exists; `apparatus_test.rb` proves no piece is written without its bed. 5 runs / 20 assertions and 16 runs / 91 assertions, green.
- Pragmatist: `Dilla.default_render_directory` raises `UsageError` naming the refusal; `test_the_wizard_default_does_not_turn_a_refusal_into_the_checkout` pins it. `dilla_test.rb`: 87 runs, 1,991 assertions, green.
- Skeptic, J Dilla Theorist: `dilla/README.md` states that no take is committed, names the command that builds `dilla.wav`, and the canon table now points at that command; `dilla/.gitignore` still carries the one deliberate exception for the take itself.
- Maintainer: `TODO.md` item 6 links the four pipeline READMEs instead of a file that does not exist.
- Ruthless Editor: `selfie/README.md` separates the three static assets from the generated, ignored manifest, and the manifest fact now has one home.
- Maintainer, second finding: the Privacy section keeps the 2026-11-24 approval verbatim and adds what the index actually carries — eight files under `lora/`, all documentation or configuration, and fifteen final renders (`SELFIE_*`, `PROMO_*`). Publication and tracking are named as separate decisions.
- Architect, subtraction: `STUDIO/selfie/{selfies.html,selfies.css,selfies.js}` are deleted. `selfies_gallery.rb` writes `selfies/manifest.js` into `selfie/selfies/`, the Rakefile checks that copy, and `selfies_gallery_test.rb` pins it; nothing tracked referenced the root trio.
- Security, adjacent: `repligen/doctor.rb` now counts loose subject media outside `sources/` as private, and `test_loose_subject_photographs_are_private_even_outside_sources` pins it. `doctor_test.rb`: 14 runs, 96 assertions, green.

## Gates after the repairs

```text
master0: PASS 0 findings; 207 measured, 0 unmeasured, 34 intentional fixtures
master0: INCONCLUSIVE 0 findings; 217 measured, 29 unmeasured (16 binary, 13 oversized), 0 intentional fixtures
rake -f repligen/Rakefile check: PASS — lora0, quality0, check0: studio contracts answer
doctor: root_boundary PASS: Exactly four real owners; tracked root files conform
doctor: private_subject_index PASS: No subject-private paths are tracked in the current index
doctor: private_subject_history INCONCLUSIVE: Local repository is shallow; reachable Git history is incomplete
doctor: BLOCKED overall — no FAIL; three checks INCONCLUSIVE (provider credential, missing subject profiles, shallow history)
suite: 59 files, 767 runs, 7,358 assertions, 0 failures, 0 errors, 2 skips
dilla 10 files 189 runs 3,049 assertions; postpro 12 files 99 runs 1,776; repligen 12 files 154 runs 930; selfie 25 files 325 runs 1,603
```

The first line is `check MASTER` at 207 measured files, one more than the 206 it measured before this ledger existed. The second is `check STUDIO`: 241 measured / 70 unmeasured became 217 / 29 because the 62 untracked files left the measured set — 21 readable text and 41 binary or oversized — and the three deleted gallery assets left it too. `selfies_gallery_test.rb` was re-run after the last README edit: 20 runs, 100 assertions, green.

## Declined, with the reason

William Strunk Jr. proposed merging `dilla/README.md`'s two Ableton recovery sections (lines 345 and 404). The second carries the "when the Live Sets are supplied" plan for a recovery that has not happened, and its owner is the operator. Merging would rewrite a plan nobody has executed; it is recorded as a lead instead.

Security proposed a pre-commit hook refusing `STUDIO/__TMP_SOURCE`. The root boundary check already failed on it and the doctor already counted it, so a hook would duplicate a detector that fired. The ignore rule is the single owner.

Theo de Raadt's finding implies a history rewrite. Refused here: rewriting a published remote needs the operator, and a published council log is not rewritten after the fact. The residue is named in the leads.

Committing the reference take was considered and refused. A multi-megabyte binary does not belong in a critique change, and the README now names the command that makes one.

## Advisory leads, not claimed

1. History residue: 62 files and 22.3 MB of private subject data remain in 303044c's history and on the remote. `private_subject_history` now includes `__TMP_SOURCE` in its pathspec, so a full clone should report them instead of passing; that is expected, not measured — this clone is shallow.
2. `dilla/README.md` carries two Ableton recovery sections (lines 345 and 404); the second repeats the first's commands and adds the plan. One home would be better.
3. The three subjects are named in tracked `PROMO_*.mp4` and `SELFIE_*.jpg` filenames and in `APPARATUS.md`'s measurements. The selfie README records a 2026-11-24 approval covering publication and distribution, so this is a decision; it is recorded so it stays one.
4. `check STUDIO` cannot reach PASS: 16 binary and 13 oversized files stay unmeasured, down from 53 and 17. The accepted gap is the same shape as `check RAILS`.
5. Timing: `apparatus_test.rb` took over 600 s while the full suite ran beside it and 113 s alone on this 4-CPU lane. Any per-file budget is only meaningful on an idle machine.
6. `STUDIO/selfie/review_assets.rb` is a ten-line entry point with one caller, the documented command in `selfie/README.md`. No change proposed.
