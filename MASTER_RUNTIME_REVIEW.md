# Runtime review (lib/master) — KISS / YAGNI / one owner

Reviewed on `master-core` against constitution method: smallest effective change,
one owner, evidence before claim. No code changes in this note; only judgment.

## Architecture (keep)

| Unit | Verdict |
|------|--------|
| `constitution.rb` | **Keep.** Prompt = file text; no second rule copy. |
| `receipts.rb` / `Ledger` | **Keep.** Small, clear; model never writes receipts. |
| `verdict.rb` | **Keep.** PASS gated by receipts + `MinimalMaster`; one claim owner. |
| `agent.rb` | **Keep.** Thin loop; step limit explicit. |
| `tools.rb` | **Keep core shape.** Six tools, path jail, protect list, destructive refuse. |
| `fix.rb` | **Keep core shape.** Scope → scan → repair → verify; git as restore bound. |
| `test/test_budget.rb` | **Keep.** Hard growth fence. |

## YAGNI / simplify candidates

| Item | Issue | Suggestion |
|------|--------|------------|
| `voice.rb` + `/tts` | Delivery chrome, not constitutional | Keep optional; default off in CI; do not expand |
| `provider.rb` (~6k) | Many presets in one file | Acceptable for zero-gem transport; avoid adding providers without a real caller |
| `Law` + 14 detectors | Principles ≫ detectors by design | **Do not** grow toward a full law catalogue; add a detector only when a principle is repeatedly violated in dogfood |
| `Fix::CHUNK = 20`, `MAX_PASSES = 3` | Ceremony risk | Fine as bounds; do not add more passes or parallel “lanes” without evidence they pay |
| `cli.rb` surface | Small | Keep commands: fix, check, prompt, status, repl |

## Tight spots (honesty)

1. **Verification heuristic** — `Ledger#verification` = last successful `run` after last write. That is necessary but not sufficient for “tests prove the change.” Documented in verdict reason strings; do not pretend it is full proof.
2. **`AUTO` command allowlist** — Necessary for unattended check/test; expand only for real dogfood friction.
3. **Scope default to working tree** — Matches constitution 1.1.0; still dangerous on monorepos. Prefer path args; cargo trees should not be default fix targets (see `CORE.md`).
4. **Product trees on same branch** — Not runtime; still inflate clone. Prefer MASTER-only default branch long-term.

## What not to build

- Hash-chained kernel ledgers / lifecycle journals (pub5)
- Second constitution or law.yml mirror
- Plugin loader that scans cargo
- Raising `test/test_budget.rb` limits without a dedicated review commit

## Dogfood gate (core only)

```sh
bin/master check lib bin test constitution.yml AGENTS.md
rake    # budget + unit tests + dogfood on runtime files
```

Do not use cargo finding counts as a gate for MASTER core.
