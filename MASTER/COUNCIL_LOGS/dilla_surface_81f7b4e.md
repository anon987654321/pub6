# dilla.html surface review

Head: `81f7b4e`, plus the tree this session left. Trigger: an operator report of a "dark grey background".

## What the dark surface is

Brgen's shell, adopted deliberately and contract-tested. `dilla/test/trym_defaults_test.rb` (`test_palette_is_brgens_and_install_metadata_agrees`) reads `RAILS/__shared/app/assets/stylesheets/_dialect_tokens.scss`, extracts `brgen-old-dark-tokens`' accent, and asserts the page's `--acc`, `--bg:#000`, `max-width:632px`, the static `theme-color` meta and the manifest's `theme_color`/`background_color`. The page opens inside Brgen Radio, so the parity is the requirement, not drift.

Rendered at 1280x900: `html` background `rgb(0,0,0)`, panels `#16181c`, accent `#1d9bf0`. At 390x844 the same, with no horizontal overflow (`scrollWidth == clientWidth == 390`).

## Repair

Two `[data-theme="dark"]` blocks existed. The earlier one (line 76, `--bg:#111211`, sage accent) was fully overridden for every colour variable by Brgen's block at line 222, and survived only for its `color-scheme:dark`. Removed the dead palette and moved `color-scheme:dark` into the surviving block.

Evidence that the subtraction is inert: the same viewport rendered through the same CDP pipeline before and after gives a maximum channel delta of `0.0`. `trym_defaults_test.rb` stays green at 60 runs, 827 assertions.

## Not changed, deliberately

The default theme stays `dark`. Making the page open on the paper palette needs `data-theme="light"`, `||'light'` in the saved-theme read, the static `theme-color` meta, and — because the contract test and the manifest assert Brgen's values — an update to that test and to `manifest.webmanifest`. That is a contract change, so it needs the operator's decision, not a quiet default flip. The Theme button already switches at runtime and persists the choice under `trym_theme`.

Recorded lead: the runtime `theme-color` is set to `#111211` for dark while the dark background is `#000`, so mobile browser chrome does not match the page. Pre-existing; not touched here.

## Recovered music data

`data/recovered_music.json` is consumed by `dilla.rb` for `progressions`, `artist_verified_progressions`, `chart_references` and `engine_modules`. `melody_motifs` (three measured chop contours, each labelled "not a full lead melody transcription") has no reader anywhere in the tree. No `DillaComposerMind` or historical composer class exists in this repository.
