# Runtime review (lib/master) — KISS / YAGNI / one owner

Reviewed on `master-core` against constitution method: smallest effective change,
one owner, evidence before claim.

## Architecture (keep)

| Unit | Verdict |
|------|--------|
| `constitution.rb` | **Keep.** Prompt = file text; no second rule copy. |
| `receipts.rb` / `Ledger` | **Keep.** Small, clear; model never writes receipts. |
| `verdict.rb` | **Keep.** PASS gated by receipts + `MinimalMaster`; one claim owner. |
| `agent.rb` | **Keep.** Thin loop; step limit explicit. |
| `tools.rb` | **Keep core shape.** Six tools, path jail, protect list, destructive refuse. |
| `fix.rb` | **Keep.** Scope → scan → repair → verify; git as restore bound. |
| `test/test_budget.rb` | **Keep.** Hard growth fence. |

## Implemented on this branch

**Default scope = constitutional core** when the operator names no paths and the
work tree is clean (`Fix::CORE_PATHS`: `lib`, `bin`, `test`, constitution and
operator docs). Falls back to the full working tree only if no core paths exist
(e.g. tiny fixtures). Uncommitted changes still win. `bin/master check` with no
args uses the same core list. This encodes the monorepo rule from AGENTS/DESIGN
in code so cargo trees are not the silent default fix target.

## YAGNI / simplify candidates

| Item | Issue | Suggestion |
|------|--------|------------|
| `voice.rb` + `/tts` | Delivery chrome, not constitutional | Keep optional; default off in CI; do not expand |
| `provider.rb` (~6k) | Many presets in one file | Acceptable for zero-gem transport; avoid adding providers without a real caller |
| `Law` + 14 detectors | Principles ≫ detectors by design | **Do not** grow toward a full law catalogue |
| `Fix::CHUNK = 20`, `MAX_PASSES = 3` | Ceremony risk | Fine as bounds; do not add more passes without evidence |

## Tight spots (honesty)

1. **Verification heuristic** — `Ledger#verification` = last successful `run` after last write. Necessary, not full proof.
2. **`AUTO` command allowlist** — Expand only for real dogfood friction.
3. **Product trees on same branch** — Not runtime; still inflate clone. Prefer MASTER-only default branch long-term.

## What not to build

- Hash-chained kernel ledgers / lifecycle journals (pub5)
- Second constitution or law.yml mirror
- Plugin loader that scans cargo
- Raising `test/test_budget.rb` limits without a dedicated review commit

## Dogfood gate (core only)

```sh
bin/master check          # defaults to constitutional core paths
rake
```
