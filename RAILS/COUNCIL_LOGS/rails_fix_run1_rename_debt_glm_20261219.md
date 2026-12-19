# Mission receipt — /fix run 1 over RAILS: the f1859e6f rename debt

The operator asked for three /fix runs over RAILS. Run 1 opened on the
freshest landing (f1859e6f, the radio→playlist rename and the dilla studio
rename) because a mechanical rename is the most likely place for a tree to
lie about itself. The rename landed without its app lane: the brgen suite at
that tip carried 9 unregistered red files (2900 runs, 8 failures, 5 errors),
every one of them a rename artifact. This pass repairs the rename instead of
registering reds — nothing here is an accepted failure. Failing-tests-first
held in the strict order: the red receipt (run_apps.rb diff, 9 files) is the
failing evidence, each repair then turned exactly those files green in one
focused rerun (81 runs, 2983 assertions, 0 failures, 0 errors, 0 skips).

## The four corruption mechanisms, and where they bit

(The suite's first receipt surfaced nine red files; two more findings below
came out of the full-suite rerun — same family, same landing.)

| mechanism | sites | defect the suite saw |
| --- | --- | --- |
| blind `radio→playlist` substitution inside HTML attribute values | `account_language_test.rb:21`, `media_report_hold_test.rb:31,80`, `report_picker_test.rb:32,33` | `input[type=playlist]` — no such input type exists; the product renders real radio inputs (`radio_button`/`radio_button_tag`, untouched by the rename) |
| missed file in the same rename | `engines/playlist/app/views/playlist/playlists/_radio_track_card.html.erb` | both render call sites ask for `playlist_track_card` (playlists/index.html.erb:40, hosted_tracks/index.html.erb:49) → Missing partial on every render of the playlist home and hosted tracks |
| grouping-dir dissolution not carried into test paths | `logo_placement_test.rb:150` | `engines/playlist/playlist/app/...` — the old path was `engines/radio` + nested `playlist/`; the dissolution removed the inner level, the sed kept both segments |
| rename renamed the machine-identity probes against the recorded wire contract | `playlist_studio_test.rb:30`, `MASTER/tools/rails/operator/release.rb:362` | both assert `"\x01dilla3000\x01"` — with literal SOH control bytes — while the served bytes self-brand `TRYM3000`, which this same commit's message declares preserved and the council log (`rails_council_critique_glm_playlist_dilla_20261219.md` line 25) records as the standing contract: "the studio test still asserts the served machine bytes contain 'TRYM3000'" |
| pin corrupted by the same substitution | `domain_registry_test.rb:111` | `%w[playlist playlist]` — the sed also rewrote the second element; the recorded design is playlist canonical first, radio the legacy accept-alias (`PLAYLIST_SUBDOMAINS = %w[playlist radio]`, registry comment; `city_subdomain_for` takes `.first`, so the order is a fact the pin must hold) |
| binary assets a content sed cannot reach | `brgen/config/demo_media/images/bergen-radio-night.jpg` | catalog `demo_media/bergen.yml:45` demands `bergen-playlist-night.jpg`; the file kept its old name → `DemoMediaTest#test_every_catalog_file_is_on_disk` red (`bergen-playlist-night` on disk-less list) |
| the generated-artifact layer edited instead of the source | `MASTER/data/tokens.yml:279` (showcase block), `:1613` (tunnel comment) | f1859e6f hand-renamed the generated `RAILS/__shared/design_tokens.yml` (`radio:` → `playlist:`) but not `DesignTokens::SOURCE`; `test_generated_token_artifact_matches_master` then measured exactly 3 drift paths, all this one cause. Repair at the correct layer: source renamed, `sync_design_artifact!` run, artifact verified byte-identical — the hand edit was faithful, it just lived in the wrong file |

## Repairs

- `type=radio` restored at all five selector sites. Product bytes untouched —
  the report picker and language choice render genuine radio inputs; the
  selectors were lying, not the views.
- `git mv _radio_track_card.html.erb _playlist_track_card.html.erb`. The
  partial's content was already playlist-flavored (class names
  `playlist_track_card*`, locale key `playlist.unknown_artist`), so the rename
  is the whole repair. Its unreachable `"R"` fallback initial (line 8, for a
  blank title under `validates :title, presence: true`) was left alone — no
  observable behavior, and MINIMUM_EXPRESSION.
- Tunnel path loses the duplicated segment:
  `engines/playlist/app/views/playlist/playlists/_playlist_tunnel.html.erb`.
  Every pin the test asserts was verified against the real bytes before the
  edit (`<svg class="playlist_brand_mark"`, the
  `now_playing → brand_mark → track_display` ordering regex, the scss pins at
  `_brgen_vertical_surfaces.scss:511-516`, no `.playlist-header h1`).
- Both machine-identity probes assert `TRYM3000` again, control bytes gone.
  This is release-blocking, not cosmetic: `release.rb`'s boot probe aborts
  every deploy with "boot: dilla is missing from Playlist" because the
  packaged bytes are a verbatim copy of STUDIO/dilla/dilla.html, whose title
  and console bridge are TRYM3000. The commit's own message and the council
  log both name TRYM3000 as preserved wire identity; the landed probes
  contradicted the landing's own contract.
- Subdomain pin restored to `%w[playlist radio]` — it now pins the ordering
  fact (canonical first) plus the alias, which is stronger than the
  pre-rename pin it descends from (`%w[radio playlist]` under the old
  canonical).
- `git mv` the demo media image to `bergen-playlist-night.jpg`; catalog and
  disk agree again. No other `radio-night` references exist (grep).
- `MASTER/data/tokens.yml` showcase block and tunnel comment renamed in the
  source, generator re-run; the committed artifact did not move by one byte.

## Critique over the pass diff

- The partial rename has exactly two consumers (grep verified); no test or
  contract pins the old filename — the contract suite stayed 150 files,
  745 runs, 0 red across the change.
- `dilla3000` exists nowhere else in MASTER/RAILS/STUDIO (grep); the two
  repaired sites were the whole population.
- `engines/playlist` and `engines/tv` carry no other `radio_`-prefixed app
  names (grep over app/ and config/).
- The one MASTER-tree line (release.rb) is tools, not `MASTER/lib`, so the
  MAP receipt rule for engine/lib changes does not trigger; the string is
  restored to its pre-f1859e6f value, so MASTER's own suite state is
  unchanged from its last green receipt.
- What this pass deliberately does not do: no red registered in
  `known_app_failures.yml`. The ledger stays empty for brgen; the runner's
  "register with a reason" escape hatch exists for accepted failures, and a
  six-hour-old mechanical corruption is not one.

## Receipts

- Baseline (the failing evidence): `run_apps.rb brgen` at f1859e6f —
  2900 runs, 15092 assertions, 8 failures, 5 errors, 1 skips, 9 unregistered
  red files (1285s).
- After the repairs, focused: the nine red files rerun together — 81 runs,
  2983 assertions, 0 failures, 0 errors, 0 skips.
- Contract suite after the repairs: 150 file(s), 745 runs, 0 red.
- Full brgen re-receipt: recorded in the INDEX row for this landing.
