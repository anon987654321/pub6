
## The model gate: `fix`, council, and perceptual critique

`bin/master fix` refuses to repair until a model passes a synthetic-repair admission test. Three routes satisfy it:

| route | invocation |
|---|---|
| provider key | `DEEPSEEK_API_KEY=... MASTER_MODEL=deepseek:deepseek-chat ruby bin/master fix` |
| gateway | `GW_KEY=... python3 /tmp/llm_gw.py &` then `MASTER_MODEL=gateway:<model> MASTER_GATEWAY_URL=http://127.0.0.1:8099/v1 ruby bin/master fix` |
| attended relay | `MASTER_MODEL=relay:<model> MASTER_RELAY_ALLOW_EXTERNAL=1 MASTER_RELAY_DIR=<dir> ruby bin/master fix` |

Facts worth knowing before spending an afternoon on this:

- `MASTER_MODEL` takes `provider:model` with a **colon**. A slash fails as `model must be provider:model`.
- A failed gate is not a test failure. It prints `master0: INCONCLUSIVE ...` and exits 2; the actual cause is on the `model0:` line above it.
- The relay is an attended session directory: MASTER writes `request-NNNN.json` and blocks for `reply-NNNN.json`. It raises `stale relay reply` if a reply from a previous run is still present, so clear the directory before reusing it. Do not delete `.session` — a daemon owns that marker.
- The agent runtime's own credential is **not** reusable here. `OH_LLM_API_KEY_REFRESH_URL` (`https://app.all-hands.dev/api/keys/llm/managed/current`) returns 401 to a sandbox shell even with its own `X-Session-API-Key` header. That is the authentication boundary working; do not route around it. Give MASTER a key that belongs to the tool.
- The three-model council and the perceptual critique need three *distinct* models. One provider satisfies `fix` and nothing else.
- `bin/master check` needs no model, and neither does `fix` on a clean tree: with no findings a model would repair nothing, so `fix` returns `PASS` without one. A model is required only when there is something to repair.

## Measuring contrast without `master capture`

`master capture` refuses on non-isolated hosts and `master probe` cannot start Chromium without `--no-sandbox`. Ferrum driven directly, with the same CDP calls probe makes, produces the same ratios. Two traps found the hard way:

- Propshaft caches the asset manifest at boot. Build CSS *before* starting the server, or every page 500s on `application.css`.
- brgen's verticals are selected by Host header (`tv.brgen.no`), not by a class. Measure through the router or the accent you read is not the accent the app sets.
