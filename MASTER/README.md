# MASTER

Constitutional agent. Rules: [`constitution.yml`](constitution.yml). Map: [`CORE.md`](CORE.md).
The constitution's `craft_sources` section maps the Ruby and Rails guides and
classic engineering, prose, typography and design references to applicable laws.
It is a thematic synthesis, not a verified rule-by-rule edition concordance.

```zsh
cd MASTER
ruby bin/master        # session
ruby bin/master fix MASTER
ruby bin/master check MASTER
ruby bin/master status
ruby bin/master prompt --full
ruby bin/master web    # requires the webrick gem
rake test
```

Native agent entry files (including `QWEN.md`) are generated excerpts of the
constitution. Agents that honor their native context files receive the rules
without an operator prompt. Managed requests and council delegates also receive
the canonical constitution. Regenerate after law changes and verify before
publication:

```zsh
ruby MASTER/bin/master agent-contracts --write
ruby MASTER/bin/master agent-contracts --check
git config core.hooksPath .githooks
```

Run these commands from the repository root. The pre-commit check reads staged
contracts, not their unstaged copies. Local hooks are optional Git mechanisms,
not server-side enforcement. Restrict main credentials to trusted GPT, Claude
and Grok integrations; require PR review for all other or unidentified agents.
Direct interpreter checks and new MASTER automation checks do not establish
complete shell confinement, prose quality or live model adherence.

A local Ollama daemon with exactly one installed model is discovered without
credentials. Otherwise select `MASTER_MODEL=provider:model` explicitly.
No configured model means offline checks only. Use a local provider when
repository contents must stay local.

Repair changes are limited to admitted files; arbitrary model shell commands
cannot bypass that boundary. Closing checks use runtime-owned commands.
Consequential redesign can invoke a read-only council: three separate
specialist conversations, twelve proposals, two reciprocal critique rounds.
Set `MASTER_COUNCIL_MODELS=ollama:first,ollama:second,ollama:third` to route
specialists to three distinct installed model names on the local daemon.
Without it, one configured model fills all roles. The receipt records each
role and model label; neither labels nor separate histories attest to model
weights, local execution or rendered and listening evidence. Use only a daemon
configured to keep repository information on the device.

[Face preview](web/index.html) works standalone with its adjacent `particles.js`.
A persistent 3D point field uses WebGL when available and Canvas2D otherwise,
including after GPU context loss. Reduced motion and hidden-tab handling remain. To connect the terminal, install
`webrick` with `gem install webrick`, then run `ruby bin/master web`. Open the
loopback URL printed by MASTER and enter its one-session access token. Browser
commands: `/status`, `/check MASTER`, `/help`, and ordinary conversation through
a configured loopback model. The gateway must be operator-controlled; loopback
alone does not prove that it will not forward prompts. No model tools or repairs
are exposed. The microphone and camera stay local. On supported browsers, microphone activation also
starts on-device dictation when the English language pack is already installed.
Review the resulting terminal text before sending. Type `/tts` in the browser
terminal to toggle speech through an installed local English voice. There is no
cloud fallback or automatic language-pack download. Run `node --test test/speech_test.cjs`
for the speech privacy and lifecycle regression tests. The Rack adapter in `web/config.ru` supports Falcon behind a TLS proxy.
It requires `MASTER_WEB_ORIGIN=https://ai.brgen.no` and a service-user-owned
0600 `MASTER_WEB_TOKEN_FILE` containing 64 random hex digits. Set
`MASTER_WEB_PORT` to the bound loopback port. No token is printed by the Rack
adapter. Public mode refuses scans and repairs and does not discover models.
A model is enabled only by an explicit loopback model configuration; keep
heavy inference off vm23.

The inherited OpenBSD service and deployer still expect pub5's Rails bundles,
assets and API contracts. The legacy deployer refuses a missing Rails runtime
before migration. Keep the production service on its existing verified release.
On a separate builder with Falcon already installed, set the public origin,
private staging token file and MASTER_WEB_PORT=53188, then run from web/:

```zsh
falcon serve -n 1 --bind http://127.0.0.1:53188
```

In another terminal with the same staging configuration, run
`ruby web/probe.rb` from MASTER/. It checks the live transport and denies scans,
repairs and invalid credentials. It refuses the production port. This is not a
cutover procedure. Preserve and verify existing paid API keys, subscriptions,
quota usage, billing webhooks, copy-review receipts, pairing, sessions, chat
history, cancellation, dashboard and event-stream contracts before cutover.
Proxy checks, native OpenBSD startup and rollback proof remain required.

Status: `PASS` · `FAIL` · `INCONCLUSIVE` · `REFUSED`.
