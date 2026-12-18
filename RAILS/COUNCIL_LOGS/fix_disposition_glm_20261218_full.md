# /fix disposition — full pub6 sweep, 2026-12-18

Pass head under review: `65ceb6f5` (main). Lane: hosted Linux, no Ruby in this
sandbox (`which ruby` → 127), so no test, capture or parse-gate ran here; every
row below is source-inspection verified, and nothing claims a suite result.
The sweep read every critique log in all five trees — `RAILS/COUNCIL_LOGS/`
(ten logs), `MASTER/COUNCIL_LOGS/` (two self-critiques), `BIZ/TODO.md`,
`OPENBSD/TODO.md` — and dispositioned each open finding.

| Finding | Disposition | Commit |
| --- | --- | --- |
| amber personas (20261218) req. 1: the canonical mark's ink is a `foreignObject` div; SVG-as-image contexts render a blank box | Solid-ink underpainting added inside the glyph clip, painted before the `foreignObject`: static contexts get glyph-shaped ink in the gradient's first stop (`#ffb999`, the `--amber-logo-peach` value), the browser's gradient covers it exactly. Hairlines already survive static mode (pure paths). | this commit |
| amber personas req. 2: hairline floor at sanctioned sizes needs a 1x/3x measurement | Deferred — needs the capture lane. Path: measure strokes 0.5–1.5 units at the `view_box "60 104 410 115"` bar render, keep what survives, update the aria label if "retro lines" stops being true. | — |
| amber personas req. 3: "Four looks from the wardrobe" spoken three times in one viewport | `home.looks.carousel` ("Karusell med garderobe-antrekk") on the swiper group, `home.looks.grid_summary` ("De samme fire antrekkene, oppført") on the details summary; en + nb landed, YAML re-parsed. The h1 keeps `title` (off-viewport, in the document title). | this commit |
| amber personas req. 4: `data-visitor-orientation` ships with "no CSS or controller behind it" | Corrected on re-verification: `MASTER/checks/lib/live/human_walkthrough.rb` consumes the marker; `IntegrityTest#test_the_walkthrough_notices_each_missing_marker` failed without it. Restored the marker on the heading. | re-verification |
| amber personas req. 5: state the guest-encounter threat model | Measured, row only: the landing CTA POSTs `/encounters` unauthenticated; guards are `require_user_session` (which provisions the guest identity via `ensure_guest_user!`), `rate_limit to: 10, within: 5.minutes` IP-keyed on `create`, AgeGate on `video`/`turn` only. Residual: guest encounter rows are unauthenticated writes bounded by that limit; the next council pass states their retention/cleanup. | this commit |
| e43854fc #1: swallowed `StatementInvalid` in `affiliate_placeholder_deals` renders a broken schema as an empty catalogue | `Rails.logger.warn("[affiliate_placeholder] #{e.class}: #{e.message}")` before `[]`, the Shared::VisitCounting reported-swallow idiom (visit_counting.rb:38). | this commit |
| e43854fc #2: placeholder rows show real merchant names beside the example notice | `deal.with(merchant: I18n.t("affiliate.example_merchant"))` — Deal is a `Data.define`, so the override is a copy; DB rows keep their seeded merchants. Keys: "Example shop" / "Eksempelbutikk", both locales re-parsed. | this commit |
| e43854fc #3: collapse the cadence shim and FEED_EVERY into Shared::FeedSlots | Deferred by the finding's own wording ("at the next feed touch") — a refactor scoped to the next feed change, not a standing defect. | — |
| e43854fc #4: name or unify the migration's LIKE rule against `tracking_url?` | Named, not unified: the 20261218090000 backfill deliberately checks only the host (its header records why), so `derive_tracked` now carries the caveat that backfilled rows are looser than the write-time derivation. Unification was rejected by the Security peer critique at the source ("advisory, no urgent change") — the site-id proof needs the importer's publisher id. | this commit |
| e43854fc #5 + 91f25a7b: helper-level fallback-ordering test; placeholder re-seed idempotency contract | Deferred under the standing rule: authored tests cannot run here, and landing an unverified test risks an unregistered red. Both are first tasks on the dev host alongside `rake test`. | — |
| e43854fc #6: inventory_version granularity | Watch only — act on a faster import cadence. Operator-side note. | — |
| e43854fc #7 + 20261218 critique: rendered proof of the placeholder band; capture review of master face and amber mannequin | Deferred — browser lane. | — |
| openhands rec 1: vendored oversized bytes unexamined by detectors | Accepted explicitly in `RAILS/OPERATOR.md` (Check or repair): the two Nerd Font woff2 files and `brgen/vendor/javascript/maplibre-gl.js` are unmeasured upstream bytes; no clean-check claim extends to them; the alternative is owned code, not a detector change. | this commit |
| openhands rec 2: full /fix with three distinct council models on a dev host | Operator-side — this sandbox has one model and no Ruby lane. | — |
| openhands rec 3: `sass-embedded` missing from the undeclared-gems table | Row added to `MASTER/AGENTS.md` (five gems now), scoped to the layout harness, not `rake test`. | this commit |
| openhands rec 4: resume or discard the paused journal | Operator state directory, outside the tree. | — |
| MASTER self-critique bba80bd5 | Closed: all three "selections landed" verified present in the tree (`test_relay_refuses_group_readable_reply`, `test_gap_tally_derives_from_the_detailed_gap_map`, `test_relay_claim_error_names_the_recovery` in `MASTER/test/`). Remaining Verdict-worst-status proposals were recorded as proposals, not accepted findings. | — |
| OPENBSD /fix entry: legacy Rails-root key (`PUB5_ROOT`/`PUB5_RAILS_ROOT`) migration | Partial: tree inventory recorded — `OPENBSD/mirror/etc/rc.d/brgen:23` (inline, both keys), `RAILS/_sync.sh:30,41` (with `/home/dev/pub5/RAILS` fallback), `MASTER/tools/master_design.rb` and `MASTER/tools/rails/build_workbox.mjs` (fallbacks); the three job services reach it through host-side `/etc/*.env`, which are not in the mirror. The cutover stays deferred: it needs the "which MASTER paths the VPS vendors" answer and installed-host compatibility, both off this box. | — |
| BIZ | No source defects found. Every open item in `BIZ/TODO.md` is an operator/evidence gate (document review, accessibility proof, propulsion claim reconciliation) — none is a code fix this pass could land. `verify.rb` PASS is already recorded in the TODO. | — |
| STUDIO | No critique logs and no open findings located: the tree holds image-generation apparatus (`selfie/APPARATUS.md`), per-subject receipts and rights/consent evidence (`__TMP_SOURCE/*/evidence/`), and retired LoRA records — operator records, not code under /fix. Nothing dispositioned, nothing changed. | — |
| 20261218 critique action 1: full `rake test` + `check RAILS` on a dev host | Operator-side; unchanged. | — |

Source changes this pass: `amber/_logo.html.erb`, `amber/home/index.html.erb`,
`amber/home/_mannequin.html.erb`, amber `en.yml`/`nb.yml`,
`__shared/affiliate_helper.rb`, `__shared/affiliate_product.rb`,
`__shared/affiliate.en.yml`/`affiliate.nb.yml`, `RAILS/OPERATOR.md`,
`MASTER/AGENTS.md`. In-sandbox verification: all four locale YAMLs re-parsed
with the new keys present, ERB tag pairs balanced in all three edited views,
The initial claim that `data-visitor-orientation` had no consumers was disproved by the walkthrough test. Not verified in the original pass:
Ruby parse, ERB render, rendered mark in static mode, the feed with the
merchant label — they belong to the next dev-host `rake test` and capture lane.
