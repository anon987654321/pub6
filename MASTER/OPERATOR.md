# Operator guide

See [constitution.yml](constitution.yml) for governing rules and [README.md](README.md) for the quick start.

## Agent integration

Native agent entry files (including `QWEN.md`) are generated excerpts of the
constitution. Agents that honor their native context files receive the rules
without an operator prompt. Managed requests and council delegates also receive
the canonical constitution. Regenerate after law changes and verify before
publication:

```zsh
ruby MASTER/bin/master agent-contracts --write
ruby MASTER/bin/master agent-contracts --check
ruby MASTER/bin/master law --diff HEAD # law locations and complete working-tree patch
git config core.hooksPath .githooks
```

Run these commands from the repository root. The pre-commit check reads staged
contracts, not their unstaged copies. Local hooks are optional Git mechanisms,
not server-side enforcement. Restrict main credentials to trusted GPT, Claude
and Grok integrations; require PR review for all other or unidentified agents.
Direct interpreter checks and new MASTER automation checks do not establish
complete shell confinement, prose quality or live model adherence. Each native
entry contains the Git blob fingerprint of the full constitution.

## Sandbox setup

Before work in an authorized disposable development sandbox:

```zsh
ruby MASTER/bin/master sandbox
ruby MASTER/bin/master sandbox --images # only for image work
ruby MASTER/bin/master sandbox --json   # structured observations and deviations
```

Prefer OpenBSD; on Linux, reuse or build a compatible portable LibreSSL in a
private prefix, then configure the supported Ruby with
`--with-openssl-dir="$LIBRESSL_PREFIX"`. Pin releases and verify their checksums.
Never replace system TLS libraries. Verify the loaded library, not the CLI:

```zsh
ruby -ropenssl -e 'puts OpenSSL::OPENSSL_LIBRARY_VERSION'
ruby -rvips -e 'p [Vips.version_string, Vips::Image.black(2, 2).width]'
```

Install native libvips and the `ruby-vips` gem only when needed. The probe does
not install anything or claim OpenBSD is available from a particular provider.
If a hosted sandbox cannot meet the contract, report the observed deviation.
Never provision vm23. A local probe PASS is not proof of an actual Ruby build,
all image operations, model behavior or production compatibility.

## Local models and repair

A local Ollama daemon with exactly one installed model is discovered without
credentials. Otherwise select `MASTER_MODEL=provider:model` explicitly, or set
`MASTER_LOCAL_MODELS=qwen3.5:2b,gemma:latest` to select the first installed
local Ollama model in preference order. Use exact installed tags (untagged
names mean `latest`). An exhausted preference list stays offline; it does
not fall through to a cloud provider. Selection is at startup, not during
a repair, and does not select vision or council models. Remote model metadata,
cloud tags and missing installations are refused before Ollama inference.
No configured model means offline checks only. Repair accepts a loopback
Ollama model, or a loopback gateway explicitly attested by the operator with
`MASTER_GATEWAY_LOCAL_ONLY=1`. Remote models are refused for repair. A gateway
attestation is not proof of its behavior. The runtime never runs `/fix` on
vm23 or when `MASTER_PRODUCTION=1`.

Run `MASTER/bin/master models plan` to inspect the advisory automatic profile
without installing anything. On an 8 GiB or larger host the initial profile
is Qwen3.5 2B (lead), Qwen3-VL 2B (vision), and Gemma 3 4B (third critic);
all three are configured as council members. At 4–8 GiB the profile uses
Qwen3.5 0.8B alone, without claiming independent council coverage. Unknown or
smaller RAM requires explicit configuration. Published weight-size estimates
and a 2 GiB disk reserve guide automatic admission, not context or RAM proof.

Run `MASTER/bin/master models prepare --auto` to select the profile when
unconfigured, install Ollama through an existing Homebrew installation if
missing, start a temporary loopback daemon if needed, and pull missing weights.
Explicit model configuration takes precedence. Without --auto, preparation
uses explicitly configured names and an installed runtime. The supervised
daemon disables cloud and limits concurrent requests and loaded models to one;
it is stopped when preparation or repair ends. An existing daemon is reused,
not restarted or reconfigured. Its cloud and network policy remains the
operator's responsibility. On hosts without Homebrew, install Ollama first.
Ordinary startup and chat never provision models.

Run `MASTER/bin/master models verify --auto` to prepare and exercise a
synthetic exact tool-call challenge and four ordered PNG colors per visual
model. No repository prompts are sent. Failed or missing capabilities remain
INCONCLUSIVE. This is not proof of artistic judgment, independent weights,
full constitutional context or successful repair.

Set `MASTER_AUTO_INSTALL_MODELS=1` to enable the same preparation before
/fix. Automatic selections exist for that invocation only; the downloaded
weights remain installed. Model pulls may require outbound registry access;
enforce network isolation before inference. No cloud model names, external
registry names or production provisioning are admitted. Installation on
vm23 is refused. Real model and full-context verification remain required.

Closing repair checks use each project's existing tests: MASTER, RAILS,
OPENBSD, STUDIO and BIZ. Missing tools, failed checks and incomplete visual or
listening evidence remain visible; one tree's green suite cannot clear another.

## Perceptual review

Optional static-page perceptual repair: on a network-isolated development host,
set `MASTER_BROWSER_ISOLATED=1`, `MASTER_CHROME_BIN` to an absolute Chromium
executable, and `MASTER_VISION_MODEL=ollama:<installed-vision-model>`. MASTER
renders a fresh isolated copy of each supported page at desktop and mobile
sizes, passes the actual PNGs to the local vision model, and feeds observations
back into repair. To clear the perceptual gate, three separately configured local
vision-capable council models must independently review each image, then all
accept after challenging peer observations. Without that council, observations
remain available but cannot certify a page. Complete static-page reviews are content-hashed and reused only for the same
owned input bytes within the current repair. Changed bytes require new renders
and review. A concrete visible FAIL can trigger another scoped pass; missing
evidence remains INCONCLUSIVE. An unchanged rejected surface stops rather than
polling reviewers. For consequential redesign, /fix can use `visual_candidates` before writing:
10–50 complete scoped alternatives (normally 12) are rendered alongside the
unchanged control at both viewports. Three separately configured local reviewers
compare each pair in two rounds, then the lead reviews actual shortlisted images.
Only admitted owned source paths may be replaced. The tool writes nothing to the
checkout and records source and image hashes; a recommendation is not final
acceptance. Use `apply_visual_candidate` with the returned receipt ID to apply
exact reviewed replacement bytes through the normal scoped, journaled tools.
Stale or superseded selections are refused before writing. The private receipt
retains the selected replacements for recovery; no other candidate source is
retained there. Final acceptance requires matching the complete owned-source
fingerprint, including dependencies, after the closing checks and council.
If nobody selects a candidate, retain the unchanged control. A modified design
requires fresh comparison; a failed comparison does not erase the last decision.
The first version supports the canonical face and self-contained static HTML,
not arbitrary Rails routes. Model context and browser failures remain explicit.
The canonical face has an owned-input mapping. Other pages may clear the gate
when their complete source is passive HTML with dependency-free basic CSS.
Unknown markup, CSS functions, scripts and linked assets remain observation-only.
Rails UI changes also run affected app system tests (shared UI changes run all
affected apps), on a network-isolated development host only. An empty or entirely
skipped system suite cannot pass. System tests establish exercised behavior,
not visual quality. Brgen, Amber and BSDPorts home system tests also capture
fresh desktop and mobile screenshots for local vision-model feedback during
repair. Stylesheets are built in the test environment before captures and UI
verification, including on a fresh checkout. Home observations do not clear the Rails route or dependency gate;
PDFs and listening likewise require separate evidence. Model review is not human visual approval.
The operator must enforce network isolation: browser proxy flags alone cannot
establish it. Do not disable Chromium's sandbox or run this on vm23.

## Recovery

Each CLI repair has a private checkpoint under the reported state directory,
with a per-checkout lock, original bytes and modes before every changed write,
plus durable receipts. After interruption, repeat the same `/fix` scope; MASTER
reopens that mission and reviews its original admitted files again. A changed
HEAD, conflicting edit, incomplete receipt or ambiguous write is reported with
the recovery directory rather than overwritten. No automatic rollback or
reuse of a previous test result. The pass budget restarts on a new process;
this is whole-scope recovery, not exact model-turn resumption. A write intent
whose original bytes still match is recorded as not applied and can be retried.
The status command reports the last durable phase, including interruption;
it does not infer that a process is still running.

A constitutional snapshot is loaded at each agent turn and shared by all its
model calls. Prompt and contract excerpt construction are memoized within that
snapshot without omitting law text. Write-intent numbering uses the journal's
exclusive lease rather than rereading every prior intent for each edit.

## Scoped repair and council

Repair changes are limited to admitted files, grouped by owner with named tests
where present. Arbitrary model shell commands cannot bypass that repair boundary.
Closing checks use runtime-owned commands. Managed writes ask for contextual
review before accepting a model's PASS. The receipt records self-review, not
independent evidence of aesthetic quality. Size signals are advisory; no fixed
file or line budget substitutes for design judgment.
Consequential redesign can invoke the existing read-only council in ordinary
or /fix turns: three separate specialist conversations, twelve proposals and
two reciprocal critique rounds. Compare subtraction, direct correction and
reuse before adding new machinery.
Set `MASTER_COUNCIL_MODELS=ollama:first,ollama:second,ollama:third` to route
specialists to three distinct installed model names on the local daemon.
Without it, one configured model fills all roles. The receipt records each
role and model label; neither labels nor separate histories attest to model
weights, local execution or rendered and listening evidence. Use only a daemon
configured to keep repository information on the device.
The second reciprocal round votes on every stable candidate ID. Qualification
requires two KEEP votes and no REJECT, with reasons from all three roles.
An empty shortlist remains unresolved; qualification is not proof of a
correct patch or independent model weights. After tests and applicable
perceptual review, /fix sends the complete final Git diff against HEAD to
three separately configured local council models for consequential edits
(three or more changed files, security/deployment/migration paths or perceptual
surfaces), or whenever the repair invoked the council. These conservative
path signals are not a semantic classifier.
All three must KEEP the actual diff; rejection, missing evidence or changed
source leaves the repair inconclusive, with edits preserved for inspection.
A concrete REJECT ballot feeds its full rationale back into the scoped repair
loop within the original pass budget. Revised bytes require fresh tests and
unanimous review. An unchanged rejected patch stops rather than polling for
a favorable vote. Missing models or failed transports do not trigger retries.
This is model review, not human approval or proof of independent weights.

## Web face and ingress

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

Rails embeds the same renderer at `/preview`, not the authenticated terminal.
Set `MASTER_WEB_EMBED_ORIGINS` to a comma-separated list of explicitly approved
HTTPS origins (for example `https://brgen.no,https://amberapp.no`); the default
allows no framing. The preview cannot connect to the API or access devices.
Open MASTER in its own tab for operator access. Configure the origin list and
verify the preview on staging before switching any Rails iframe URLs in production.
Rails keeps its legacy embed contract by default. After the native preview is
verified, set `MASTER_WEB_PREVIEW=1` in each consuming Rails service and restart
it. To revert the Rails side, unset the flag and restart against the retained
legacy service. This flag is not proof of the native service's readiness.

The Rails ingress bridge can be rehearsed separately with
`MASTER_WEB_INGRESS=1`, an existing dedicated `MASTER_INGRESS_TOKEN` (at least
16 bytes, distinct from the operator token), and an explicitly configured local
model. Its health and rails_master webhook retain the legacy wire shape;
requests are stateless, rate-limited per process, and isolated from operator
conversation. Rails supplies the transcript. No other jobs, cron triggers,
external inference or tool execution are enabled. Keep the bridge disabled on
production until privacy, response delivery and rollback have been verified.
This is not restoration of the legacy session store or paid API.

Rehearse the new face on a separate HTTPS origin by setting
`MASTER_WEB_PREVIEW=1` and `MASTER_WEB_PREVIEW_URL` in the consuming Rails app.
`MASTER_WEB_URL` continues to identify the legacy service; optionally set
`MASTER_WEB_INGRESS_URL` to migrate only server-to-server ingress after its
own verification. Unset these overrides to restore the preceding contract.
Do not replace the legacy origin or redirect billing, pairing or chat routes
merely because the new face passes its staging probe.

## Staging rehearsal

The inherited OpenBSD service and deployer still expect pub5's Rails bundles,
assets and API contracts. The legacy deployer refuses a missing Rails runtime
before migration. Keep the production service on its existing verified release.
On a separate, unprivileged development host with Falcon already installed,
run from the repository root:

```zsh
ruby MASTER/web/probe.rb --rehearse
```

If Falcon is unavailable, run `ruby MASTER/web/probe.rb --rehearse --webrick`
with the existing WEBrick gem. This exercises the same application dispatcher
and HTTP assertions, not Falcon or the Rack server integration.

The rehearsal uses port 53188, a fresh temporary token and state directory,
no inherited model credentials, and one supervised Falcon process group. It
compares served assets against the checkout, checks content-security hashes,
and verifies that its listener is released. It refuses vm23 and root. The
result proves loopback transport only, not browser rendering, TLS, native
OpenBSD service startup, legacy API compatibility or rollback.

The staging configuration follows Falcon's documented production interface,
`falcon host`, rather than the development-only `falcon serve` command.
It binds HTTP/1.1 on loopback, disables the cache and uses one worker.
It refuses production and is not yet a production service configuration.
See https://socketry.github.io/falcon/guides/deployment/index.

For a manually supervised listener, set the public origin, private staging
token file, MASTER_WEB_PORT=53188 and an existing absolute XDG_STATE_HOME
outside the source tree, then run from web/. Public runtime state is stored
under master/web in that state directory, independent of release revision.
Production public web runs without local model inference.

```zsh
falcon host
```

In another terminal with the same staging configuration, run
`ruby web/probe.rb` from MASTER/. It checks the live transport and denies scans,
repairs and invalid credentials. It refuses the production port. This is not a
cutover procedure. Preserve and verify existing paid API keys, subscriptions,
quota usage, billing webhooks, copy-review receipts, pairing, sessions, chat
history, cancellation, dashboard and event-stream contracts before cutover.
Proxy checks, native OpenBSD startup and rollback proof remain required.


## Browser acceptance

On an isolated, unprivileged development host with Ruby, WEBrick, Node and
Playwright Chromium available, run from the repository root:

```zsh
node --test MASTER/test/face_browser_test.cjs
```

Playwright is an optional test dependency, not a MASTER runtime dependency.
An external installation can be selected through `NODE_PATH`. The test starts
a loopback service on port 53188 with a temporary credential and state,
checks three viewports, reduced motion, real terminal requests, idle rest,
context loss and preview controls, then stops the service. Do not run it on
vm23. This is browser interaction proof, not independent aesthetic review
or production TLS acceptance.

## Law lookup

Find full laws without scrolling the corpus:

```zsh
ruby MASTER/bin/master law
ruby MASTER/bin/master law --search typography
ruby MASTER/bin/master law BRINGHURST PRESERVE_FIRST
ruby MASTER/bin/master law --related SOLID
ruby MASTER/bin/master law --audit
ruby MASTER/bin/master law --evidence PRESERVE_FIRST REACH
```

Lookup distinguishes current rules from historical entries, including all
original statement metadata. Search lists every match; it is navigation,
not an applicability verdict. Audit distinguishes shared IDs from current and
historical-only entries, and lists registered narrow detectors, not proof of
full-law enforcement. Related laws follow explicit historical parent links.
The constitution's `craft_sources` section maps engineering and design references to applicable laws; it is a thematic synthesis, not a verified edition concordance.
The evidence guide names the kinds of proof and concrete acceptance questions
for every current law; historical-only entries remain available separately.
It is a review aid, not a verdict or a new source of policy. In repair,
`evidence-gap: LAW_ID reason` records a missing requirement in the model
reply and blocks PASS. A successful closing test cannot erase that gap.
Repair still receives the full governing corpus.

