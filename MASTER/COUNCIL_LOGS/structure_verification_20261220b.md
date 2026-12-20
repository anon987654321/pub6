# Repository structure verification (second pass) — 2026-12-20

Continuation of offline source inspection for cosmetic inventory items 001–005, 008, 015, 019–026, 030.

## Findings (no source change required)

- **001**: Root metadata is minimal and necessary (`.editorconfig`, `.gitattributes`, `.githooks`, `.github`, `.gitignore`, `AGENTS.md`, the five project roots). No extraneous root files.
- **002**: No `.cursorlaws` or parallel law-discovery mechanism at root. Law discovery is owned by MASTER constitution + detectors.
- **003 / 004 / 015**: Agent entry projections (`MASTER/CLAUDE.md`, `MASTER/QWEN.md`, `.github/copilot-instructions.md`) are byte-identical and generated from `constitution.rb`. `MASTER/GLM.md` differs (as expected for that front-end). Canonical owner is the generator; projections stay.
- **005**: `.gitignore` is large (506 lines) but organised by category. No evidence of independently maintained duplicate ignore rules that conflict with the earlier observation that identical app RuboCop files inherit the common configuration.
- **008**: Obsolete `pub4`/`pub5` strings that remain are either (a) compatibility markers and stored-data migrations already tracked in RAILS council logs, or (b) intentional production-host path checks. Free renames (TOTP issuer, NodeInfo URL) already landed earlier. No further MASTER-side rename is safe without the named migration stories.
- **019**: Demo / example / sample files that exist (Amber demo wardrobe, Dilla melody demos, selfie consent examples, `env.sample`) have controllers, views or are clearly scaffolding. Not unreferenced.
- **020–026**: No camelCase directory names observed. Underscore-prefixed directories (`__templates`, `__shared`, `__logo`) follow the project’s existing convention for shared/template material. Single-child directories that appear are mostly intentional layout (`workflows`, `data`, `lib`, test support). No mass-flattening indicated.
- **022 / 023**: `MASTER/bin/` and `MASTER/script/` names are short and purposeful (`master`, `companion`, `bootstrap-ruby`, `run-suite`). No needless prefixes/suffixes.
- **030**: Natural owners already respected for the items inspected; generated projections and ledger loaders stay with their generators.

## Evidence

- Directory listings, `md5sum` on agent projections, `find` for naming patterns, `git grep` for obsolete names, inspection of demo file presence vs controllers/views.
- Prior structure receipt (`structure_verification_20261220.md`) already covered 007, 009, 016–018, 027–029.
- `master check MASTER` PASS at the inspection revision.

These are observed no-change dispositions. The numbered inventory items remain open until the finishing phase records them at their natural owners; this log only supplies the source evidence.
