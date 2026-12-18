# Council critique — tree0 and the reorganisation plan

- Date: 2026-12-18
- Main model: this session's own LLM (OpenHands agent), seated as `relay:openhands`
- Roster: Architect, Maintainer, Skeptic, QA Engineer, Security, Performance, Typographer
- `distinct_models`: 1. Advisory only; no ballot here closes a consequential repair.
- Constitution: v1.6.13, blob 57ed6d96, sha256 0cca5d49
- Head measured: 02203f7. Method: full directory walk, digest comparison, reference grep. `git ls-files` not used, so untracked-but-present files are included.
- Subject: the repository tree as rendered in tree0, and the reorganisation plan, which the operator withdrew from the root on 2026-12-18 and whose surviving figures and leads live here.

## Measured

```text
tree0: 4,444 files, 203.8 MB, 693 directories, deepest path 10 levels
pack0: .git size-pack 182.2 MiB, 41 loose objects
depth0: directories per level 8, 28, 88, 160, 211, 74, 49, 45, 23, 7
leaf0: 459 leaf directories, 240 holding two entries or fewer
binary0: 458 binary files; 293 png, 100 jpg, 56 svg, 16 woff2
weight0: STUDIO 150.2 MB, RAILS 46.8 MB, BIZ 3.7 MB, MASTER 2.6 MB, OPENBSD 292 KB
media0: STUDIO/dilla/__MY_OLD_WORK 13 files 84.1 MB; STUDIO/selfie 15 media 60.3 MB; RAILS/brgen/config/demo_media 65 files 10.1 MB
shots0: RAILS/test/screenshots 247 files 13.6 MB
pdf0: BIZ 8 PDFs 2.9 MB beside their HTML sources
dup0: 20 cross-app content-identical groups; 11 share a relative path, 9 do not (462 KB of garment webp, shared affiliate against amber wardrobe)
proj0: 5 agent projections, 1,072 lines, every one carrying the generated marker
ci0: .github/workflows/constitutional runs on workflow_dispatch only; steps are rake verify in MASTER and node --test RAILS/test/*.test.mjs
```

## The withdrawn plan

A proposal lived at the repository root as `SWEEP.md`, written at `91f25a7b`, and the operator removed it on 2026-12-18. Its still-true figures and the leads worth keeping stay here, because the file no longer exists to own them.

Its Wave 1 total was 187.7 MB. Two lines did not match the tree I measured:

- `STUDIO/__TMP_SOURCE/`, listed at 22.3 MB, does not exist at 02203f7.
- It counted 71 Markdown files; I count 66.

The rest held: demo_media 10.1 MB, BIZ PDFs 2.9 MB, 15 `.keep` files, 247 screenshots at 13.6 MB. Without the stale line the removable set is 165.4 MB and the checkout lands at 38.4 MB, the same end state by a shorter path.

Leads from its later waves, measured at 02203f7: 8 font files at 2.3 MB, two of them Nerd Font cuts of 1.0 MB each; 15 `.keep` files; 66 Markdown files at 1.0 MB; `RAILS/brgen/engines` at 574 files and 4.7 MB across five engines; `MASTER/lib/master/council_report.rb` at 354 lines.

## Tested and refused at this head

Three of those leads died on measurement.

- Flattening `OPENBSD/mirror` would break five pinned readers. `MASTER/tools/openbsd/static_dns.rb` names three paths, and `readiness.rb`, `cutover.rb` and `mirror.rb` resolve `OPENBSD/mirror#{path}` against a git tree. The mirror path is the deployment destination, so its depth is the specification, not debt. `solve2` is withdrawn.
- The 15 `.keep` files each sit alone in their directory. Nothing to clean, and each keeps an empty log, storage or queue namespace alive.
- `JetBrainsMonoNerdFont-Bold.woff2` at 1003K is declared at weight 700 in `_fonts.scss` and copied by `build_all_css.rb`. It is used. The legacy `lg.ttf` and `lg.woff` total 9.5K, too small to buy anything.

What survives from those waves is the one-file namespace test, the five-engine question in brgen, and the 66 Markdown files.

It was right about the screenshots and I was wrong. My reference grep found none of the 247 names in any test or TODO, and I called them 13.6 MB of orphaned evidence. The owner is `MASTER/tools/rails/operator/capture.rb`: it crawls each app's public GET routes and photographs every route shape, and `test_rails_capture.rb` asserts how the lane marks stale and duplicate files. The names are never written down, because the lane globs the directory. So the set has a reader, the only honest pruning lever is a fresh capture diff, and no screenshot leaves without that run. The open question is withdrawn.

## Seats

**Architect.** The tree is one product split five ways, and the split is sound: MASTER owns law and tooling, RAILS owns applications, the other three own their domains. The structural debt is not the five roots; it is depth inside them. OPENBSD/mirror is a vendored root filesystem of 69 files at 260 KB whose paths reach six segments, and it produces most of the 10-level maximum. The flattening I first proposed does not survive: the mirror path is the deployment destination and five tools pin it, so the depth is the specification. What remains is the one-file namespace test. Second lead: 240 thin leaf directories out of 459. A directory holding one file is a namespace that has not earned a name, unless it is a fixture or an intentional empty namespace.

**Maintainer.** The five agent projections are correct as generated artifacts, and they are also 1,072 lines that drift the moment nobody verifies them. `agent-contracts --check` proves them today because I ran it. Nothing runs it on push. That is the same defect as every other gate in this repository: the checks exist, the enforcement does not.

**Skeptic.** Do not call the 38 MB end state a compaction until the media exists somewhere else and the digests are recorded. `STUDIO/dilla/__MY_OLD_WORK` is the operator's old work; its name is a claim about value, not a verdict. Deleting it to hit a number would be the exact trade the constitution forbids.

**QA Engineer.** The screenshots are the largest evidence gap. 247 files, 13.6 MB, and no test names one. Either a gate outside the repository reads them or nothing does. Both answers are useful; guessing is not. The duplicate census also shows the hygiene test is narrower than the problem: `app_duplication_test.rb` compares same relative paths, so it cannot see the 9 garment images duplicated between `__shared` and `amber`.

**Security.** No credential material in the tree; `tracked_secrets_test.rb` already owns that check. One note: the PAT pasted into this session's chat is exposed in a transcript and needs rotation at the provider. Nothing in the repository caused it, and nothing in the repository should record it.

**Performance.** The pack is 182.2 MiB for a 203.8 MB worktree, so history is dominated by the same media the worktree is. Removing 165.4 MB of media from the tree without rewriting history leaves the pack near 182 MiB; a clone still pays for it. Decide whether the goal is a small checkout or a small clone, because only the second needs history surgery.

**Typographer.** The tree reads well once the columns share one axis and the sizes share one unit. Two flaws remain in the rendering, not the repository: `1013K` sits beside `1.0M` because the scale switches at a binary boundary, and the symlink target floats far right of its row. Neither affects the repository; both affect whether a reader trusts the numbers at a glance.

## Solutions, with numbers

```text
solve0: untrack media after archiving it. dilla 84.1 MB, promos 54.7 MB, demo_media 10.1 MB, screenshots 13.6 MB, BIZ PDFs 2.9 MB. Checkout 203.8 to 38.4 MB. Needs an external store plus a manifest of names and SHA-256. Blocks: operator consent for personal media.
solve1: enforce the gates in CI. Add push and pull_request triggers running check on all five trees, the contract suite, and agent-contracts --check. Blocks: Ruby 3.4 in the runner for the contract suite, and the 45 minute job cap.
solve2: flatten OPENBSD/mirror into OPENBSD/etc and OPENBSD/rc.d. 69 files, depth 6 to 2. Same commit must update every deploy script that names a mirror path.
solve3: absorb thin leaf directories. 240 candidates of 693 directories. Exclude MASTER/test/fixtures and intentional empty namespaces.
solve4: settle the 9 duplicated garment images, 462 KB. Either one owner with the other app pointing at it, or record them as accepted and widen app_duplication_test to content comparison so the next copy is visible.
solve5: keep the 5 projections only while agent-contracts --check runs somewhere. Without that, 1,072 lines drift silently.
```

## Disposition

- Accept as proposals: solve1, solve3, solve5.
- Withdrawn: solve2, on the evidence in "Tested and refused at this head".
- Accept with operator consent: solve0. I will not untrack personal media on my own judgement, and I will not delete it to hit a target.
- Answered: the capture lane reads the 247 screenshots; prune only through a fresh capture diff.
- Refused: executing the reorganisation in one pass. The withdrawn proposal said the same, and PRESERVE_FIRST requires per-target manifests and before and after checks.
- Refused: rewriting history to shrink the pack. That is a separate decision with a separate blast radius.

## Status

PROPOSAL ONLY. Nothing in this log has been executed; no repository file changed except this log. The numbers are measurements at 02203f7. The tree is 203.8 MB, 68 percent of it media, and the largest single defect is that none of the repository's gates run unless a person runs them.
