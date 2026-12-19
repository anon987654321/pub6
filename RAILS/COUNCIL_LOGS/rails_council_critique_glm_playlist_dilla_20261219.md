# Council critique over the playlist rename and the dilla.html integration naming

Written 2026-12-19, review run over the actual final diff against HEAD
`1eaa737a` (299 paths: 198 renames, 91 modified, 1,137 insertions and 1,133
deletions). Single-model critique, per the hosted-agent repair protocol in
MASTER/OPERATOR.md: one model (GLM, z.ai gateway) sits in every roster seat and
writes its proposals, peer critiques and ballots. This is not independent
deliberation — agreement, reviewer count and simulated perspectives are not
independent proof (PRODUCTIVE_DISSENT). One model's approval never closes a
consequential repair (Council::INDEPENDENCE_GAP); the landing carries the
operator's explicit mandate, and the verdict below records status honestly.

Operator mandate, quoted: "radio" should be renamed back to "playlist";
"TRYM integration" should be renamed and repurposed to dilla.html integration
into brgen playlist app.

## What the diff actually does

| change | shape |
| --- | --- |
| engines/radio grouping dissolves | the bare grouping dir held two full engines and no owner content; `engines/playlist/` and `engines/tv/` now follow the sibling convention (dating, maps, marketplace, messenger) |
| product naming radio → playlist | vertical entry, host, packages, cert env, JS modules, Stimulus controller, CSS classes, locale keys and copy, test class names, home_feed constants, seeder prefixes |
| radio kept as legacy alias | `SUBAPP_ALIASES["radio"]` and `PLAYLIST_SUBDOMAINS = %w[playlist radio]`; canonical host flips to playlist (`.first`), radio still resolves |
| TRYM integration → dilla.html | studio controller, routes and comments name the served file (dilla.html); `trym_public` → `dilla_public` on both sides of the release contract (RAILS reader, MASTER release.rb writer); RAILS display strings say "dilla" |
| wire contract preserved | STUDIO's dilla.html registers `window.trym` (STUDIO/dilla/dilla.html:4226) and self-brands TRYM3000; the two RAILS accessors still read `contentWindow.trym`, and the studio test still asserts the served machine bytes contain "TRYM3000" |
| provenance preserved | Radio Bergen external references (J Dilla artist/title/id), whyp.it host, SoundCloud credit; only the in-tree crate name became Playlist Bergen |
| receipts untouched | TODO.md, COUNCIL_LOGS and PARTICLE_CRITIQUE.md keep their original scope |
| product_intent completed | bsdports line added — the intent block had covered ten products while the registry admits four apps; the design ledger's "ten products" inherited the omission |

## Seats, proposals, falsifying checks

| seat | strongest objection | consequence | smallest correction (taken) | falsifying check |
| --- | --- | --- | --- | --- |
| Architect | the grouping dissolve is the riskiest move: six registration points (Gemfile, Gemfile.lock remotes, MASTER's brgen_vertical_surfaces registry, coverage-contract maps, routes comments, i18n globs) must agree | a stale registration surfaces as a missing engine at render, not at load | all six updated; engine_layout, model/controller coverage contracts now pass | `ruby RAILS/test/run_all.rb engine` — red before the lockfile fix, green after |
| Security | frame-ancestors and MACHINE_POLICY unchanged; the studio still serves only `self` sources with `frame-ancestors` for the app alone | none observed — the rename touches names, not policy | none; policy bytes unmodified | diff the controller: only the comment and the `dilla_public` path changed |
| Skeptic | the locale merge was the near-miss of the session: duplicate top-level `playlist:` blocks after the mechanical rename — YAML silently keeps the last duplicate and the first block's ten keys vanish | `translation_missing` on six tunnel keys; worse, a silent merge could have dropped unrelated keys | the two blocks merged into one 114-key block, zero overlap, structure verified by reload in both locales | `i18n_resolution_test` went red (6 keys) → green after the merge; locale_contract 383 assertions green |
| Accessibility | DOM ids and aria labels renamed in lockstep with CSS (`playlist-library` id, `playlist_nav` label, tunnel classes) | a half-renamed id would break keyboard reach of the library | all consumers renamed in the same pass; keyboard contract green | `keyboard_reachable_controls_test` within the 745-run green suite |
| Typographer | Norwegian copy: en blocks already say "Playlist navigation", nb said "Radionavigasjon"; the nb forms follow the tree's brand-English convention ("Fra Playlist Brgen") with "spillelisten" where the noun is generic | brand split across locales | nb: "Playlistnavigasjon", "Nytt i Playlist", "spillelisten" in prose and about copy | read nb.yml merged block; locale_contract green |
| NNGroup UX Researcher | the front page's radio unit becomes the playlist unit; naming now matches the product's own intent line ("Listen to and discover music.") | none; consistency improves | no behavior change; copy flipped in en+nb | home_playlist_unit_test green |
| Web Designer | CSS classes were renamed as a family (radio_home_* → playlist_home_*); two mechanical artifacts (`playlist_playlist_list/card`) collided with the route-helper contract's helper-shape pattern | a false-positive contract failure; a reader could mistake the class for a helper | renamed into the existing `playlist_home_*` family (list, card) | `engine_route_helpers_test` red (1 hit) → green |
| Ruthless Editor (bench) | `radio_tunnel_catalog` → `playlist_tunnel_catalog` in the helper keeps the queue concept intact; the "external-reference radio" comment became "external-reference playlist" — accurate, if slightly awkward | none | accepted | read helper diff |
| Shannon (bench) | residue census after three passes: 40 lines mention radio, every one classified — HTML radio inputs, form helpers, the demo username `radio_outsider`, the legacy alias block, the two wire accessors, one emoji file, one vendor file | renaming any of these would be a defect, not polish | keep set documented in the ledger | the pass-2 census listing, reviewed line by line |
| Meadows (bench) | the canonical-host flip changes which host generated URLs use before DNS carries playlist.<city-apex> everywhere | links to a non-resolving host for cities without records | the registry comment now states the DNS fact set and names the OPENBSD owner's worklist; radio stays resolvable | `city_subdomain_for(:playlist, entry)` returns "playlist"; DNS records are outside this tree — open item |

## Peer critiques (one round, single model)

- Architect to Skeptic: the merge is the right call; the falsifying test caught it before landing, which is the contract suite doing its job. Keep the merge script in /scripts (operator-side), not the tree.
- Skeptic to Architect: agreed — and the same six-point agreement risk applies to the symlink the detector caught: `brgen/public/tunnel.html` pointed at the old engine path. Retargeted; detector moved from INCONCLUSIVE (1 unmeasured) to PASS.
- Security to Architect: confirm `dilla_public` is created by release packaging only, never committed; the archive path list renamed with the same names.
- Accessibility to Typographer: the nb copy flip reads naturally; keep brand-English consistent with the unit locales.
- Shannon to Skeptic: the keep-set documentation is the difference between a rename and an archaeology dig; retain the census in the ledger, not in code.

## Ballots

| seat | decision | reason |
| --- | --- | --- |
| Architect | KEEP | all six registration points agree; engine contracts green |
| Security | KEEP | policy bytes unchanged; secrets env names are operator-owned and disclosed |
| Skeptic | KEEP | the merge defect is fixed and fenced by the same test that caught it |
| Accessibility | KEEP | ids, labels and classes moved in lockstep |
| Typographer | KEEP | en/nb conventions consistent |
| NNGroup UX Researcher | KEEP | naming now matches declared product intent |
| Web Designer | KEEP | class family coherent; no dangling selectors in the diff |
| Ruthless Editor | KEEP | no needless words added; comments state the new truth |
| Shannon | KEEP | 40 kept lines, each classified and documented |
| Meadows | INCONCLUSIVE | the DNS/zone rename belongs to OPENBSD's owner; generated URLs point at hosts whose records are not verified from here |

Two affirmatives, no explicit veto: the patch stands as proposed-only evidence.
One model's KEEP is not independent proof; the landing rides on the operator's
explicit mandate plus the mechanical gates below.

## Evidence

- `ruby bin/master check RAILS`: PASS, 0 findings, 3,887 measured (421 binary), 0 unmeasured.
- `ruby RAILS/test/run_all.rb`: 150 files, 745 runs, 0 red, ledger clean.
- `node --test RAILS/test/*.test.mjs`: 114 pass, 0 fail (includes the renamed playlist_brgen_tunnel contract).
- `rake test` (MASTER): 1,286 runs, 15,047 assertions, 7 failures, 7 errors, 13 skips. Decomposition: 13 environment-only (libvips missing ×7, ferrum/chrome ×1, zsh missing ×5 — ncurses mirrors unreachable in this sandbox), 1 pre-existing at base (`TestBudget` root-entry assertion vs `MAP.md`/`mov.rb`, both landed before this session). None trace to the rename.
- Ruby toolchain: user-space Ruby 3.4.7 + portable LibreSSL 4.1.1 (LIBRESSL_FIRST verified via `OpenSSL::OPENSSL_LIBRARY_VERSION`), psych 5.2.2, webrick 1.9.2.

## Evidence gaps and returned work

- App suites (`bin/ci` per app) not run: frozen bundles and the pinned Rails source are not installed in this sandbox. The contract suite is the push-path gate; the app suites remain separate acceptance (INCONCLUSIVE here, not PASS).
- Rendered and live acceptance: source never proves pixels. The tunnel, studio and front-page surfaces need the rendered lane before live acceptance (AESTHETIC_CONVERGENCE, TRUTHFUL_STATUS).
- OPENBSD owner: zone, relayd and acme entries still serve radio.brgen.no; the playlist.brgen.no records exist only where provisioned. The registry comment records this.
- Operator environment: `BRGEN_RADIO_ANDROID_CERT_SHA256` → `BRGEN_PLAYLIST_ANDROID_CERT_SHA256` and `RADIO_BERGEN_OWNER_EMAIL` → `PLAYLIST_BERGEN_OWNER_EMAIL` must be renamed in the deployment environment with the next release.
- STUDIO keeps the machine's identity (window.trym, TRYM3000 branding, its own suite); renaming that is a separate STUDIO-tree decision.
