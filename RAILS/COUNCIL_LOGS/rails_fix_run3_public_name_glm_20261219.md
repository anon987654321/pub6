# Mission receipt — /fix run 3 over RAILS: the name is the product

Run 3 critiqued the delta that landed while runs 1 and 2 were in flight
(`c1ba2294`, `77ae8a12`, `db77ca66`, `1ce29549`, `b4f8012f`) and then swept
the one thing every mechanical rename leaves behind: the places a content
substitution cannot reach — user-facing copy, a public static page's inline
manifest, and a system prompt. The rename's recorded decision is that the
vertical's public name is playlist and radio survives only as the legacy
accept-alias (domain_registry's comment, the f1859e6f message, the council
log). Four spots still addressed the visitor as "radio".

## Findings and repairs

- **`MASTER/lib/master/public_compute.rb:37`** — the public-chat system
  prompt described Brgen's cities as offering "radio and TV". A visitor
  asking about the music site is told "radio" while the canonical host is
  playlist.brgen.no. Now "playlist and TV". No test pinned the old string;
  MASTER's suite re-run for the receipt (1286 runs, 0 failures).
- **`brgen/config/locales/nb.yml:248,1022`** — Norwegian display copy still
  said "radioen" where English says Playlist (`local_playlist: New in
  Playlist` vs `Nytt i radioen`; `create_playlist: Create one to start the
  playlist.` vs `... starte radioen.`). The word-boundary sed that did the
  rename could not see the Norwegian definite form. Now "Nytt i Playlist"
  (the title form, matching nb.yml's own vertical-name row `playlist:
  Playlist` at line 200 and the same commit's `gi Playlist noe å oppdage`)
  and "starte playlisten" (the loanword's natural definite). The commit's
  own added Norwegian copy mixes Spilleliste and Playlist for common nouns;
  both repaired lines use the canonical product name, which is the naming
  decision on record.
- **`brgen/engines/playlist/public/tunnel.html`** — the standalone wireframe
  prototype served from the engine's public dir brands itself "radio.brgen.no"
  three times (title, visible h1, and an inline base64 data-URL manifest with
  name/short_name), plus a "Radiospiller" nav label. The rename never reached
  this file. Now playlist.brgen.no in all three, manifest re-encoded (decoded
  and verified), and the nav label reads "Spilleren". The "RADIO BERGEN #1"
  track title stays: it is the real name of a real whyp.it upload —
  provenance, not branding.
- **`MASTER/tools/rails/build_workbox.mjs:27`** — comment named "the radio
  tunnel"; the tunnel is the playlist tunnel. Comment-only.

## Cleared — inspected, recorded, no change

- `fallback_drift_lint.rb:176-177` narrates "radio nests its engines one
  level down (engines/radio/<sub>)" — history, and still true as history; the
  acting code beneath it (`EngineRoots`) globs `*/engines/**/app` recursively
  and `PATHS` carries the post-dissolution roots, so the traversal sees the
  new layout.
- `council.rb:64` routes `RAILS/brgen/.*(radio|playlist)` to the Sound
  Engineer seat — matching both names is correct while legacy paths exist.
- `vertical_forms_test.rb:98` carries an unused destructured variable that
  `ruby -w` names; rubocop is clean (UselessAssignment does not fire on
  multiple assignment) and no lane gate runs `-w`. Not a defect.
- The dilla commits' integration: the new dilla.html fetches only
  `/data/dilla.json` (line 511), which is exactly what release.rb packages
  and the studio controller serves; `data/grooves.json` is the Ruby engine's
  input mirrored into browser constants; the CSP's connect-src 'self' allows
  the fetch. TRYM3000 appears 21 times in the updated file, so run 1's
  machine-identity pins hold against the new bytes.

## Receipts

- MASTER rake test: 1286 runs, 15196 assertions, 0 failures, 0 errors,
  1 skip (the MAP rule's same-day receipt for a MASTER/lib touch).
- RAILS contract suite: 151 file(s), 747 runs, 0 red.
- node --test RAILS/test/*.test.mjs: 114 pass, 0 fail.
- brgen focused i18n surfaces (leftover_english_chrome, vertical_forms):
  15 runs, 77 assertions, 0 failures.
- run_apps.rb amber bsdports master at this tip, earlier in the run window:
  651 / 297 / 7 runs, all 0 failures, 3/3 parsable receipts; brgen's full
  receipt recorded in the INDEX row for this landing.
