# Completion checklist

Operator-authorized 2026-11-26. Inventory at `7ef6c1eef238`.

This is the human execution index, not a second task queue. Historical entries remain evidence of their own revisions, not current completion.
Where an old registry no longer exists, use the current natural owner and
reconcile before removing the historical entry. An unchecked item
may be partially implemented, awaiting acceptance, or intentionally deferred.
Update its canonical owner with evidence before checking it here. Do not count
overlapping requirements twice. Never equate a source commit with runtime proof.

Work in dependency order; continue independent work past blockers. Preserve
existing behavior, laws, rights, credentials and operator-owned material.
Live vm23 deployment remains deferred until explicitly authorized. Horizon
items require the recorded pick/workstream and normal Law-gated admission.
Paid operations and external rights decisions retain their existing gates.

## Current MASTER priorities

Baseline: [`4dc75b0`](https://github.com/anon987654321/pub6/commit/4dc75b06d86b7873b548b9a19de10306babb4d23), 2026-12-13. This file owns MASTER and cross-tree orchestration. The other project files own their execution and acceptance; historical receipts below are retained. An unchecked item is not necessarily a missing implementation.

Current source review: [`1cd4172`](https://github.com/anon987654321/pub6/commit/1cd4172ce8ce86bbc40153b17bf89cf4faa1b6d3), 2026-12-17. Historical receipts retain their original scope. Current-revision runtime and live acceptance remain unproved.

Historical GLM offline verification: `1da43614` on branch `fix/glm-todo-reconciliation`, 2026-12-17 (PR-only). Offline on hosted Linux, user-space Ruby 3.4.13 with LibreSSL 4.4.1: MASTER suite 1106 runs, 10531 assertions, 0 failures, 1 skip; `check MASTER` PASS, 0 findings across 194 measured files. Historical baseline and receipts below retain their original scope. No native runtime or live acceptance is established by this source review. See the 2026-12-17 receipt below for the full offline verification and the external audit's evidence gaps.

GLM per-pass critique wiring, 2026-12-17, offline hosted Linux, user-space Ruby 3.4.13. `/fix` no longer reserves semantic, perceptual and council critique for the closing verdict: every pass that produced writes now closes with the three critiques while revision budget remains. `Council.review_patch` ballots (with the advisory persona roster) run each write pass `required: true`; a recorded rejection returns as `@council_feedback` revision data for the next pass and flags its files for repair ordering beside detector findings; a perceptual `FAIL` from `Perception.review_pages` feeds the existing visual-rejection plumbing mid-mission; absent reviewers are recorded as visible `council_stage` gaps or logged view gaps, never silent skips. The closing review skips re-reviewing an identical already-accepted patch digest (no vote polling on unchanged bytes), and recorded critique objections stay visible in the verdict reason when a mechanical floor fails first. Mechanical detectors remain seeds and the constitutional floor — unchanged gates, shifted emphasis. The council publishes chat logs: every specialist ballot and persona roster stage records the verbatim exchange — model label, system prompt, the full user prompt including the reviewed diff, and the raw reply — inside the `council_patch` and `council_stage` receipts, streams in the `council0` receipt line, and replays through `master council-report`'s new `chats` section; interrupted and stale reviews keep their completed exchanges, and a review where no ballot completed records no vote or chat keys at all. Evidence: full MASTER suite green, 1120 runs and 11181 assertions across all 67 test files (`test_council` asserts the published exchange against the recorded requests, including the interrupted-review absence contract; `test_council_report` replays the `chats` section for ballots and roster stages); `check MASTER` PASS 0 findings across 195 measured files after the detector flagged and a method split repaired a 29-line test helper. No live local model or multimodel inference ran; scripted providers prove the loop plumbing only. The sandbox installed zsh, ksh and chromium to clear environment-only test reds and enable real browser-backed system lanes.

Three relayed mandates landed and receipted, 2026-12-19, on MASTER after `73bb495a`: the reconciliation lives in [COUNCIL_LOGS/design_methodology_internalisation_glm_20261219.md](COUNCIL_LOGS/design_methodology_internalisation_glm_20261219.md). The 16 cognitive-architecture items are resolved — fifteen native strategies in `lib/master/reasoning.rb` under explicit call budgets with per-step receipts (`test/test_reasoning.rb`, 28 runs), one carried (ReAct to `Agent`); the registry's `deterministic` entry is the zero-model-call path over the verified laws/checks suite. The design methodology is internalised through constitution v1.6.14 (COGNITIVE_ECONOMY, CONTEXTUAL_DENSITY, CALM_TECHNOLOGY, INTERACTION_CONTINUITY, PRODUCT_CHARACTER, the five-candidate AESTHETIC_CONVERGENCE ladder, three deterministic detectors with good/bad fixtures, `data/law_evidence.yml` rows) and product intent through the `apps.yml` product_intent block; no parallel design file was created. Two residuals stay open on external input: (1) per-theme reconciliation of the nineteen collapsed checklist groups needs the expanded checklist text before it can be recorded; (2) the design council's render-dependent rows (its table rows 1, 10–14, 17–19) remain INCONCLUSIVE under the source-never-proves-pixels rule and are tracked in the [RAILS backlog](../RAILS/TODO.md#design-council-follow-ups-at-1eaa737a). Sandbox suite triage and repairs at `ffcc808c`, user-space Ruby 3.4.5 (umask 002, no sudo, no system packages): the first full run exposed 23 reds and every one is now accounted. Two were genuine and are repaired in-tree: the budget test's stale root allowlist against the deliberate `MAP.md` (c72d7d6a) and `mov.rb` (95f3b932) entries; and the `master_source` fixture, whose `mkdir_p` inherited the caller's umask and created exactly the directories `check_directory!` correctly refuses under umask 002 — the fixture now pins umask 022 so it tests the check, not the caller's shell (the product check is untouched; 14 runs, 169 assertions, 0 failures). Provisioning webrick as a gem cleared the browser-file error, whose browser-dependent tests now skip cleanly. The remaining 13 reds are provision-gated: 7 need libvips (`test_rails_capture`), 5 need zsh (`test_tools`, `test_tool_gates`), 1 needs ferrum (`test_probe`); system packages require sudo this sandbox does not have. The 13 skips are likewise environment-gated and identified: 6 `test_browser` (lightpanda binary), 2 `test_parser_binding` (libxml2 builds), 2 `test_biz_verify`, 2 `test_maintenance_coordination` (direct HTTP), 1 `test_visual_candidates` (rendered pixel compare). Full sandbox provisioning then cleared even those, with no sudo: Debian dependency closures (libvips42, zsh, ksh93 and their transitives) resolved from the trixie Packages index and extracted with dpkg -x into /tmp — system libc excluded so LD_LIBRARY_PATH cannot shadow it — static Chrome for Testing 159 on PATH, and the rubygems set (vips, ruby-vips 2.3.0, ferrum, nokogiri; the bare `vips` gem 8.15.1 cannot set pngsave's flags-typed `filter: :all`). Receipt at main after `9c48a068`: `rake verify` exits 0 in-sandbox — `master agent-contracts --check`, dogfood `master check MASTER` PASS 0 findings across 242 measured files, the suite 1286 runs / 15193 assertions / 0 failures / 0 errors / 0 skips, boot smoke green. The verify gate earned its keep: it flagged four ruby_long_method findings (BOUNDED_LOAD, threshold 25 body lines) invisible to the test suite — one inherited from the model_probe backoff commit, three in reasoning.rb. Upstream repaired them at `d2657816` (registry entries through `native_entry`, `tot_branches` plus `score_thoughts`, `got_merge_round`, `log_failed_attempt`); this session had converged on the same four seams independently, and after the upstream fix landed its version was kept — foreign work is preserved, not duplicated. This receipt proves the sandbox gate over that repair; the off-host lane's exact-revision receipt remains its own receipt class.

1. PRs [#75](https://github.com/anon987654321/pub6/pull/75), [#76](https://github.com/anon987654321/pub6/pull/76), [#78](https://github.com/anon987654321/pub6/pull/78), [#79](https://github.com/anon987654321/pub6/pull/79), [#81](https://github.com/anon987654321/pub6/pull/81) and [#82](https://github.com/anon987654321/pub6/pull/82) are merged. Constitutional 1.6.7, screenshot deduplication and bounded persona review landed in [#89](https://github.com/anon987654321/pub6/pull/89), [#90](https://github.com/anon987654321/pub6/pull/90) and [#93](https://github.com/anon987654321/pub6/pull/93). No open PRs remain at this revision. Verify the integrated native runtime; review clearance does not establish full acceptance.
2. The repair journal already persists transitions, pass budgets, interruption recovery, scope, constitution identity and prior mission references. Complete remaining cross-mission supervision, provider recovery and exact-revision acceptance. A prior full repair reported repeated 504s; no completion claim.
3. Prove reciprocal independent council, alternatives, rendered/audio evidence and measured convergence; distinguish fixtures from live inference.
4. Complete non-local operations, free-provider and sandbox admission, one command surface, secure publication and local-first speech. Preserve privacy and existing capabilities.
5. The original 3,800-particle humanoid is restored by [1cd4172](https://github.com/anon987654321/pub6/commit/1cd4172ce8ce86bbc40153b17bf89cf4faa1b6d3), retaining speech, prompt and session changes. Constitution 1.6.10 protects it. Measure real devices, HTTPS, input, animation, microphone, latency and accessibility. Preserve legacy ingress, paid API and pairing until separately verified.
6. Reconcile the UX campaign, 300-item cosmetic inventory and historical findings at their owners; run current-revision acceptance off-host before authorized release.

## Refinement discovery (2026-12-19)

The 300-item list was treated as candidate seed, not 300 confirmed defects.
`master refinements [TREE|PATH] [--json]` and every `/fix` mission now discover
source-observed leads with source location, proposed change, acceptance
criterion and an explicit evidence gap. `/fix` records a bounded
`refinement_leads` receipt (20 of N, with the bound) and places the leads
touching each write scope in the task as advisory material, never as detector
findings. First scan: MASTER 5, RAILS 133, STUDIO 4 leads; the RAILS bulk is
identical-content and method-shape leads, which are leads, not deletion orders.
Existing mechanisms (repair journal, transient retry, council, reasoning
registry, model probe, visual candidates, fix metrics, standing intents, face)
are reconciliation targets, not new work. Musical and photographic items
remain with their native tools (`dilla` measurement, `photo-review`, capture);
no listening, rendering or live acceptance is claimed here.

Tree backlogs: [RAILS](../RAILS/TODO.md), [OPENBSD](../OPENBSD/TODO.md), [STUDIO](../STUDIO/TODO.md), [BIZ](../BIZ/TODO.md).


## Execution order

- [ ] Secure credentials and establish supported checkout/runtime.
- [ ] Consolidate admission, execution and judgment in one kernel. Preserve the terminal, browser and voice contracts.
- [ ] Extend the repair journal to all mission types: durable phase handoffs, interruption recovery, provider admission and bounded convergence without repeated operator intervention.
- [ ] Unite model routing across conversation, repair and council without weakening disclosure policy.
- [ ] Coordinate concurrent owners and compare-and-swap publication; reject conflicting writes, preserve foreign work and verify the integrated revision.
- [ ] Qualify the existing sandbox and local runtime automatically; reuse verified pinned tools without production builds or silent dependency drift.
- [ ] Bind proof to exact source, dependency closure, governing revision, environment and command; reuse only evidence whose inputs remain unchanged.
- [ ] Extend architectural survey and counterfactual repair in Scan and Fix: compare deletion, absorption, derivation, inversion, reuse and correction; prove behavior and reject unjustified growth.
- [ ] Measure provider input, output, cache and cost receipts per qualified outcome; remove repeated context without suppressing evidence or law coverage.
- [ ] Finish /fix candidate exploration, reciprocal council, synthesis and proof. Run independent mechanical, semantic and perceptual observations against one baseline; serialize effects and reverify. Compare actual renderings and audio, test controlled regressions and retain rejected alternatives.
- [ ] Extend existing research and receipt owners for source-bound discoveries, negative results and self-critique; adopt only proven improvements and generalizable lessons.
- [ ] Reconcile historical backlog and current registries.
- [ ] Complete authorized Rails features and refinements.
- [ ] Complete STUDIO and BIZ pipelines.
- [ ] Consolidate normative authority; derive law indexes, agent contracts and spoken views from it without losing laws or stable IDs.
- [ ] Return product-specific mechanisms to their natural owners; preserve shared contracts and native production safeguards.
- [ ] Consolidate source, configuration and documentation with evidence. Keep five project roots. Retire obsolete namespaces, adapters and dependencies only after current owners and data migrations are verified. Review editorial hierarchy and rendered artifacts. Preserve exact historical provenance in Git.
- [ ] Run current-revision regression and acceptance suites.
- [ ] Deploy and verify vm23 when authorized.
  Beyond the steps above, it needs the off-host rehearsal under
  [MASTER web continuity](#master-web-continuity). `openbsd_appliance` and
  [OPENBSD acceptance](../OPENBSD/TODO.md#operator-dependent-acceptance)
  verify the deployment afterwards.
- [ ] Run /fix across all five roots until measured convergence.
- [ ] Complete the December 9 cosmetic review (300 operator-approved opportunities).
  Review root/tree hygiene and duplicates (001–030), language-aware source formatting
  (031–060), constitutional hierarchy and speech (061–090), CLI and voice (091–120),
  documentation (121–150), Rails visual foundations and components (151–210),
  Brgen, Amber, BSDPorts and MASTER face (211–240), OpenBSD (241–260),
  STUDIO (261–280) and BIZ print/editorial work (281–300). The finishing phase
  does not establish completion: inspect each lead, preserve behavior and evidence,
  and record exact changes or a justified non-change at the natural owner.
  Start with verified duplicate groups, screenshots, obsolete naming and root metadata;
  keep native agent discovery and historical evidence. Use actual captures for visual work,
  native off-host parsers for OpenBSD, and document/claim reconciliation for BIZ.
  The initial review found no duplicate active root ignore rules. Identical app
  RuboCop files inherit the common configuration; native contract projections
  also have distinct discovery paths. Preserve these copies. `pub5-alert` still
  has cron, watchdog, network and CPU-monitor callers and persistent state;
  retire that name only with a compatibility migration and off-host checks.
  Moved all 247 loose Rails PNGs to `RAILS/test/screenshots/` with unchanged
  blob identities; updated the capture writer and its tests. Retired `RAILS/.pub5`
  after checking the complete tracked tree for callers and confirming that its
  sole adapter, `MASTER/contracts/rails.rb`, no longer exists. Historical bytes
  remain in Git. Runtime capture verification remains outstanding.
  The constitutional finish rule and ten generated projections were updated;
  six native configuration files retain identical active directives. Product
  introductions and selected stylesheet comments were refined. The following
  numbered inventory is the original scope, not a completion claim.

**Repository structure.**
001: Keep only necessary root metadata; 002: Review .cursorlaws discovery; 003: Generate six identical agent contracts; 004: Remove independently maintained law copies; 005: Consolidate redundant ignore patterns.
006: Review root ignore history; 007: Remove unnecessary tracked placeholders; 008: Remove obsolete repository names from active docs; 009: Retire unused RAILS/.pub5; 010: Migrate pub5-alert compatibly.
011: Consolidate loose screenshots; 012: Identify identical screenshots; 013: Keep historical visual evidence accessible; 014: Separate source from generated assets; 015: Identify canonical files and projections.
016: Remove accidental backups; 017: Remove editor recovery files; 018: Remove machine metadata; 019: Review unreferenced demonstrations; 020: Normalize directory capitalization.
021: Review underscore-prefixed directories; 022: Remove needless filename prefixes; 023: Remove needless filename suffixes; 024: Review old/new/final names; 025: Review single-child hierarchies.
026: Review repeated parent names; 027: Match executable modes to entrypoints; 028: Remove accidental source executable modes; 029: Verify symlinks and their names; 030: Prefer existing natural owners.

Mechanical form sweep, 2026-12-20, at the revision carrying this paragraph:
items 031 to 038 measured over every tracked text file. Trailing whitespace
remained in four files. The two vendored OFL licence texts keep their bytes.
The six whitespace-only lines in `STUDIO/dilla/dilla.html` and one trailing
space in `STUDIO/postpro/README.md` are gone. Three text files gained their
final newline: `BIZ/PDF_MANIFEST.md`, `BIZ/__templates/bob.html` and
`RAILS/COUNCIL_LOGS/rails_council_critique_openhands_303044c.md`; every other
file without one is an image, font or archive. Seven runs of three or more
blank lines in `STUDIO/dilla/dilla.html` collapsed to one blank line; the
only other run is vendored `RAILS/brgen/vendor/javascript/maplibre-gl.js`,
left as upstream shipped it. Tabs remain only in the embedded worker script
inside `dilla.html`, which is verbatim upstream text. No ASCII separator and
no comment-box line exists in a tracked Ruby or Markdown file. Executable
bits sit on `.githooks/*` and the OpenBSD `rc.d` and `daily` entrypoints.
Ruby files without `frozen_string_literal` are the Rails-generated
`db/schema.rb` files and the two 2026-12-19 migrations. Evidence:
`check MASTER` PASS 0 findings over 252 files, `check STUDIO` PASS over 253,
`check BIZ` PASS over 12; `dilla.html` parses to 479 nodes under Nokogiri.
Not closed here: items 034 to 050 beyond these measurements, and 001 to 030.

**Mechanical form.**
031: Remove insignificant trailing whitespace; 032: Normalize final newlines; 033: Remove excess blank lines; 034: Use language-native indentation; 035: Remove manual tab alignment.
036: Remove ASCII separators; 037: Remove comment boxes; 038: Remove oversized file banners; 039: Normalize intended frozen-string declarations; 040: Normalize Ruby quoting without changing strings.
041: Remove redundant parentheses; 042: Remove unnecessary semicolons; 043: Normalize operator spacing; 044: Normalize collection spacing; 045: Normalize method separation.
046: Normalize multiline arguments; 047: Normalize multiline hashes; 048: Normalize trailing commas; 049: Normalize chained-method indentation; 050: Remove patch whitespace.
051: Normalize rescue formatting; 052: Preserve emitted heredoc bytes; 053: Remove assignment columns; 054: Normalize class declaration spacing; 055: Normalize private method sections.
056: Normalize JavaScript indentation; 057: Normalize JSON without value/order drift; 058: Normalize YAML without parsed drift; 059: Normalize HTML attribute wrapping; 060: Normalize ERB without rendered whitespace drift.

**Constitution and speech.**
061: Lead with preservation and truth; 062: Order independent laws by importance; 063: Order clauses by dependency; 064: Place fundamentals before applications; 065: Preserve precedence.
066: Lead laws with imperatives; 067: Remove needless introductions; 068: Prefer active voice; 069: Name vague referents; 070: Avoid needless MASTER repetitions.
071: Prefer concrete verbs; 072: Remove redundant qualifiers; 073: Remove bureaucratic phrasing; 074: Remove needless intensifiers; 075: Shorten hard-to-speak sentences.
076: Improve spoken pauses; 077: Reduce parentheses; 078: Expand ambiguous spoken abbreviations; 079: Normalize law titles; 080: Normalize evidence phrasing.
081: Normalize prohibitions; 082: Distinguish principles and examples; 083: Consolidate explanations without lost obligations; 084: Subordinate examples; 085: Normalize author/book references.
086: Place foundational references first; 087: Improve transitions; 088: Remove redundant quotations; 089: Verify spoken and agent projections; 090: Compare normative meaning.

**Terminal and voice.**
091: Remove CLI help columns; 092: Order commands by use; 093: Lead with conversation; 094: Place variables after commands; 095: Shorten descriptions.
096: Normalize metavariables; 097: Normalize optional argument notation; 098: Remove repeated explanations; 099: Normalize variable descriptions; 100: Use imperatives.
101: Normalize event names; 102: Remove decorative diagnostic prefixes; 103: Remove decorative success marks; 104: Remove decorative failure marks; 105: Reduce ANSI color.
106: Reserve color for meaning; 107: Remove repeated status headings; 108: Reduce startup repetition; 109: Order startup facts by importance; 110: Normalize error punctuation.
111: Make errors actionable; 112: Normalize durations; 113: Normalize byte sizes; 114: Normalize counts and plurals; 115: Preserve full paths.
116: Normalize receipt display without schema drift; 117: Remove machine punctuation from speech; 118: Improve acronym pronunciation; 119: Do not speak decorative syntax; 120: Align terminal/web/voice editorial form.

**Documentation.**
121: Lead README with purpose; 122: Describe human needs; 123: Put installation after purpose; 124: Link long technical detail; 125: Remove duplicate installation text.
126: Remove duplicate deployment text; 127: Do not restate laws in ordinary docs; 128: Preserve native agent projections; 129: Move migration history out of introductions; 130: Keep provenance in Git/evidence.
131: Correct stale repository references; 132: Correct stale commands; 133: Correct stale paths; 134: Correct stale app references; 135: Verify Markdown links.
136: Normalize heading case; 137: Remove trivial headings; 138: Remove redundant bold; 139: Remove ornamental rules; 140: Prefer prose to needless tables.
141: Normalize fence languages; 142: Prefer zsh examples; 143: Remove needless exclamation marks; 144: Remove superlatives; 145: Remove generated filler.
146: Remove robust/scalable boilerplate; 147: Prefer use to utilize; 148: Prefer to to in order to; 149: Preserve creative voice; 150: Read principal introductions aloud.

**Rails visual foundations.**
151: Normalize spacing rhythm; 152: Review arbitrary pixels against tokens; 153: Normalize type scales; 154: Normalize line heights; 155: Remove excess tracking.
156: Remove needless uppercase; 157: Reduce competing weights; 158: Normalize muted contrast; 159: Normalize heading margins; 160: Normalize paragraph spacing.
161: Reduce radius variation; 162: Remove gratuitous shadows; 163: Remove gratuitous gradients; 164: Remove gratuitous glows; 165: Remove ornamental glass.
166: Remove unnecessary borders; 167: Reduce nested cards; 168: Prefer space to boxes; 169: Normalize separators; 170: Align content edges.
171: Normalize icon strokes; 172: Normalize icon sizes; 173: Normalize icon/label gaps; 174: Normalize avatar crops; 175: Normalize image placeholders.
176: Preserve visible focus rings; 177: Preserve distinct disabled states; 178: Normalize dark neutrals; 179: Review motion without flattening expression; 180: Preserve product identity.

**Rails components.**
181: Normalize primary button type; 182: Normalize secondary button type; 183: Normalize links; 184: Normalize label placement; 185: Normalize field spacing.
186: Remove redundant placeholders; 187: Normalize validation copy; 188: Normalize validation placement; 189: Normalize auth hierarchy; 190: Normalize password visibility controls.
191: Normalize search fields; 192: Normalize search results; 193: Normalize empty copy; 194: Remove excessive empty illustrations; 195: Normalize loading indicators.
196: Normalize skeleton proportions; 197: Normalize notification type; 198: Normalize unread marks; 199: Normalize notification badge placement; 200: Align bottom navigation.
201: Normalize mobile headers; 202: Normalize modal spacing; 203: Normalize drawer spacing; 204: Normalize close controls; 205: Normalize carousel indicators.
206: Align carousel edges; 207: Normalize gallery controls; 208: Normalize pagination; 209: Normalize consent banner type; 210: Normalize offline surfaces.

**Product surfaces.**
211: Refine Brgen wordmark; 212: Quiet feed metadata; 213: Align voting controls; 214: Give local images prominence; 215: Refine composer type.
216: Simplify community cards; 217: Refine dating profile type; 218: Quiet dating splash; 219: Simplify map chrome; 220: Simplify marketplace cards.
221: Normalize prices; 222: Refine takeaway menus; 223: Preserve former restaurant design strengths; 224: Normalize menu photographs; 225: Quiet radio chrome.
226: Refine playlist art; 227: Refine TV channels; 228: Normalize message spacing; 229: Refine Amber grid; 230: Normalize garment crops.
231: Refine outfit composition; 232: Normalize wardrobe category type; 233: Simplify wardrobe analytics; 234: Review three-way Amber logo copies; 235: Refine BSDPorts density.
236: Normalize version/maintainer metadata; 237: Wrap long port names; 238: Match face wordmark to Brgen; 239: Refine particle continuity; 240: Align face transcript with CLI.

**OpenBSD.**
241: Refine pf comments; 242: Refine relayd comments; 243: Refine httpd comments; 244: Refine acme-client comments; 245: Refine nsd comments.
246: Normalize zone form without record drift; 247: Normalize independent zone group spacing; 248: Normalize rc.d headers; 249: Normalize shell form; 250: Normalize variable declarations.
251: Normalize function spacing; 252: Normalize maintenance diagnostics; 253: Normalize syslog wording; 254: Remove maintenance banners; 255: Refine root cron comments.
256: Refine daily/weekly documentation; 257: Review script names without breaking callers; 258: Refine vps-deploy.8; 259: Simplify host README; 260: Separate current host state from history.

**STUDIO.**
261: Normalize terminal output; 262: Normalize config presentation; 263: Refine preset descriptions; 264: Remove exaggerated photographic words; 265: Separate measurement from opinion.
266: Normalize film stock names; 267: Normalize camera names without key drift; 268: Normalize photographic metadata; 269: Normalize contact-sheet type; 270: Normalize contact-sheet spacing.
271: Normalize comparison labels; 272: Quiet photographic evidence framing; 273: Normalize output names; 274: Separate final and intermediate renders; 275: Normalize Dilla terminology.
276: Normalize music metadata; 277: Quiet RG-69 chrome; 278: Refine model catalogue prose; 279: Separate recovery records from introductions; 280: Preserve controls and Avedon restraint.

**BIZ.**
281: Normalize cover hierarchy; 282: Normalize heading scale; 283: Normalize paragraph measure; 284: Normalize paragraph spacing; 285: Normalize baseline rhythm.
286: Normalize footnotes; 287: Normalize figure captions; 288: Normalize table type; 289: Align financial numbers where useful; 290: Normalize citations.
291: Normalize Norwegian punctuation; 292: Normalize English punctuation; 293: Normalize currencies without value drift; 294: Normalize units without quantity drift; 295: Normalize print margins.
296: Review widows/orphans; 297: Remove decorative print elements; 298: Review redundant HTML CSS declarations; 299: Compare HTML and PDF editions; 300: Preserve claims, calculations, assumptions and sources.

  Close each item only with a source diff, an observed no-change disposition or
  a recorded exception supported by its natural owner. Do not count a prompt,
  an inventory entry, or a file move as proof of an unrelated item.

## /fix MASTER open decisions

Tree-owned open entries are tracked in [OPENBSD](../OPENBSD/TODO.md); historical evidence remains here.

- [x] Verify typed syntax receipts on the current runtime. Off-host Ruby 3.3.8,
  revision `f9f83c6`: `test/test_agent.rb`, 38 runs, 311 assertions, no failures,
  errors or skips. Syntax receipts bind the final file hash and prove syntax
  only; /fix still requires the product suite for final PASS.
- [ ] Operator decision (PINNED_FETCH): local models are pulled by tag, not
  digest; `brew install ollama` is not version-pinned.
- [x] /fix RAILS: move Brgen surface inventory and engine traversal to
  `MASTER/tools/rails/operator/brgen_vertical_surfaces.rb`; update MASTER consumers,
  the Rails test loader and mirror archive. The inventory stays one owner.

## December proposal disposition

Tree-owned open entries are tracked in [RAILS](../RAILS/TODO.md), [OPENBSD](../OPENBSD/TODO.md), [STUDIO](../STUDIO/TODO.md) and [BIZ](../BIZ/TODO.md); historical evidence remains here.

### MASTER refinement leads disposition — 2026-12-20

`master refinements MASTER --json` at this revision yields five advisory leads.
None is a confirmed defect; three sit on intentional law fixtures and two are
low-confidence architecture observations.

- Fixture leads (no change): `html_img_alt/bad.html` missing alt and dimensions,
  and the good fixture also missing dimensions. These files exist solely as
  detector targets under `MASTER/test/fixtures/laws/`. The detectors and their
  good/bad pairs remain the owners. Acceptance stays the existing law tests.
- `identical_content` MASTER/CLAUDE.md == MASTER/QWEN.md (and the other
  generated entry projections). Source `MASTER/lib/master/constitution.rb`
  writes the same constitutional excerpt under each agent front-end name.
  Callers resolve through the generator; independent content does not exist.
  Observed no-change disposition: keep the generated projections.
- `method_clones` shape similarity between `fix_metrics.rb` and
  `standing_intents.rb`. Both are YAML ledger loaders with distinct required
  keys, validation rules and domain semantics. Extraction would create a
  shared abstraction without proven behavioural identity. Observed no-change
  disposition: leave the natural owners; revisit only if a differential test
  later shows identical edge cases.

Evidence: `master refinements MASTER --json` reports the five leads;
`master check MASTER` PASS 0 findings over 252 measured files; the three
fixture leads are excluded from ordinary measurement by design.
