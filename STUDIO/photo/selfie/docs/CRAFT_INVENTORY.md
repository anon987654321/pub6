# Independent photographic craft inventory (SC-14)

Reconciliation of the historical photographic recipes, references,
directions and presets that carried through pub4 and pub5 into this
checkout, against Git history and the governing law file. Sources of
record: `STUDIO/photo/selfie/README.md` (the recovered PHOTOGRAPHY.md,
written 2026-08-25 against pub4@5c1529710 and restored verbatim),
`STUDIO/photo/selfie/config/guides.yml` (the pub4-era notes distilled
into runtime data), and the Git history of this checkout. The pub5
checkout itself is external; its unrecovered artifacts are named
`missing`, never guessed.

Every `retained` row names the current owner path and the revision that
moved it. Every row's existence is asserted by
`STUDIO/photo/selfie/test/craft_inventory_test.rb`, which loads the
declared fixtures and configs without any MASTER agent, model provider,
or spend.

## Retained

| Historical artifact | Current owner | Evidence |
| --- | --- | --- |
| pub4 PHOTOGRAPHY.md (four-layer model, prose) | `STUDIO/photo/selfie/README.md`, restored verbatim; provenance block records pub4@5c1529710 | README "Recovered provenance" block; commit history of the README |
| The four failure layers as runtime data (`geometry`, `light`, `expression`, `optical_signature`) | `STUDIO/photo/selfie/config/guides.yml` (`layers:`) | `Studio::Lora::Guides.load` returns `layers` with the four keys |
| House grade default and film presets | `STUDIO/photo/postpro/lib/presets.rb` with `STUDIO/photo/postpro/postpro.rb` | presets load; the README pub5 mapping names this owner |
| Uncanny render-tell metrics and their ratchet | `STUDIO/photo/postpro/uncanny.rb` | `texture`, `specular_spread`, `clipping`, `tonal_range` readings; vips bound lazily |
| Editorial directions (presence, gesture, intimacy, counterpoint) | `STUDIO/photo/selfie/config/guides.yml` (`editorial.directions`) | `Guides.load.fetch("editorial")["directions"]` returns the four |
| Historical sittings and assemblies (shot compiler input) | `STUDIO/photo/selfie/config/guides.yml` (`historical_sittings`, `assemblies`) | `Guides.load` returns both keys |
| LoRA dataset rules and training standards | `STUDIO/photo/selfie/lora.rb` (craft vocabularies) with `STUDIO/photo/selfie/config/training_standards.yml` (schema, dataset, quality, review) | standards document loads; schema 1 |
| Inference profiles (flux_dev_lora and the model table) | `STUDIO/photo/selfie/config/guides.yml` (`calibration`, `flux_prompting`, `cinematic_craft`, `scenario_composer`) | `Guides.load` returns the four keys |
| MASTER-side normative rules (formerly pub5 `MASTER/data/laws.yml`) | `MASTER/constitution.yml` v1.7.0 | the constitution is the single normative owner; projections derive from it |
| Consent, thresholds and demo wardrobe configuration | `STUDIO/photo/selfie/config/consent.example.yml`, `config/thresholds.yml`, `config/demo_wardrobe.yml` | tracked files; private subject material and per-subject consent records stay outside the checkout |
| The generation lane (repligen client) | `STUDIO/repligen/client.rb` beside `STUDIO/photo/selfie/` | README pub5 mapping: "the generation lane is `./` with `../repligen/client.rb`" |

## Missing

| Historical artifact | Disposition |
| --- | --- |
| The pub5 `STUDIO/lora` tree itself (dataset directories, reference photographs, per-subject weights) | Private subject material never entered pub6 and pub5's Git history is not recoverable from this checkout. Code recipes survive through the retained rows above; the private datasets stay with their subjects. `missing` here means "not recoverable from pub6", not "lost by this repository". |
| The pub5-era `MASTER/data/laws.yml` as an executable Law catalogue | Retired deliberately: `MASTER/constitution.yml` is the one normative owner (ONE_OWNER). The old catalogue is retained in pub5's Git, external to this checkout. |
| The repligen chain engine as pub5 shipped it | Not migrated; the README records the replacement (the generation lane through `STUDIO/repligen/client.rb`). The chain files remain recoverable from pub5's Git. |

## Fixture plans

The companion test loads `guides.yml`, `training_standards.yml` and
`thresholds.yml` in-process, walks every `retained` row of this
document, and asserts the named owner exists and the named key parses.
No MASTER agent, no provider credential, no spend: the whole acceptance
runs offline in under a second.
