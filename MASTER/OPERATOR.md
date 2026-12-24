# Operator guide

See [constitution.yml](constitution.yml) for governing rules.

[Receipt shapes](data/receipt_schema.yml) and [review evidence classes](data/review_evidence_classes.yml) describe runtime records. Model-declared classes are not proof. Untagged or unsupported candidate ballots retain their decision and are marked `inconclusive_evidence_class`; runtime-bound diff and image inputs are recorded separately. Neither is independent release acceptance.

Model requests use a total elapsed deadline (`MASTER_MODEL_TIMEOUT`, seconds;
default 900, or the attended relay's configured wait plus one second).
Discovery, context preflight, retries and response parsing share that budget
within a request. An expired client request does not attest to server-side
cancellation. Local inference may remain silent during prefill; it is not
limited by a separate 300-second read timeout.

## Start

On a development machine with Ruby installed, never on vm23 for repair:

```zsh
cd MASTER
bin/master
ruby bin/master check MASTER
ruby bin/master fix --list
ruby bin/master fix --dry-run MASTER
ruby bin/master fix MASTER
ruby bin/master status
ruby bin/master deploy all --plan
ruby bin/master prompt --full
ruby bin/master law --digest
ruby bin/master web
rake test
rake verify
```

For committed Rails changes, run `BASE=origin/main rake rails_lint` from
`MASTER` with the Rails RuboCop toolchain installed. Full app tests remain
separate. No hosted CI or automatic dependency installation is required.

Bare `ruby bin/master fix` in a terminal shows the repair targets — the five trees and `all` — with their tracked file counts, and then the endpoints this host can run, when it offers more than one. Arrows or `j`/`k` move, `enter` chooses, `q` leaves without a run. `--list` prints both lists without starting one, `--dry-run` prints the plan a named scope would run — endpoint, free admission, push, and the checkpoint it would continue — and changes nothing, and a pipe or `MASTER_SELECT=0` keeps the older behaviour of repairing every tree. A tree whose last mission did not finish says `unfinished at <phase>, <age>` in place of its file count, and choosing it continues that mission.

`/fix` edits tracked files by default. After each passing mission on pub6
main, it commits verified edits on `main` and pushes to origin. Staged paths
the mission did not touch stay in place. Set `MASTER_FIX_PUSH=0` to keep
edits local without committing.

Ctrl-C interrupts the native turn. Incomplete tool exchanges reset rather
than replay; earlier writes and receipts remain. Provider cancellation
is unproved.

Bare interactive startup prefers OXLLM and FreeLLMAPI for public text.
Free repair never installs an inference engine; authorize gateway disclosure
or reuse the existing sandbox model through the attended relay. Work stays on
main; free-model work publishes only with verified direct-publication
authority. Web mode requires WEBrick.
On Android, `bin/master mobile` checks capabilities. With
[Termux:Widget](https://github.com/termux/termux-widget) installed,
`bin/master mobile --install-widget` creates a private foreground shortcut;
refresh or add the widget. `--remove-widget` removes only the unchanged
shortcut. No background startup or wake lock. On iOS, add the HTTPS web
face to the Home Screen.

## Terminal

The prompt shows where ordinary text goes: public, local, relay, remote or
offline. Use /help for common commands, /help all for the full list, /help operator for releases and
/status for checkout, routes, repair and last-turn details.
Set MASTER_COMPACT=0 to see the detailed startup and prompt.

Use /browse HTTPS_URL or /research for public reads without inference.
“Read OWNER/REPO on GitHub” fetches the public repository page, not the
checkout. A bare repository name must match the checkout's GitHub origin.
/work selects a local workspace. /ask sends one public message without
tools or project context.

/dilla renders four bars through STUDIO and repeats the WAV locally through
afplay or ffplay. It does not generate new bars during playback. Press Ctrl-C
to stop and discard the temporary WAV. No model, download or player
installation is required by the command.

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
not server-side enforcement. Restrict main credentials to the eight authorized
model families — GPT (OpenAI), Claude (Anthropic), Grok (xAI), GLM (Zhipu),
Nemotron (NVIDIA), DeepSeek, Kimi (Moonshot) and Qwen (Alibaba) — on free or
paid tiers, verified from trusted runtime or authenticated integration
metadata. Every other unlisted or unidentified family must stop and report;
no unlisted agent ever borrows a privileged credential.
Direct interpreter checks and new MASTER automation checks do not establish
complete shell confinement, prose quality or live model adherence. Each native
entry contains the Git blob fingerprint of the full constitution.

### Manual repair from a hosted agent

When asked to /fix, use the model already serving the agent session.
With an authorized terminal and relay, use the attended workflow below.
With repository tools but no usable relay, perform a manual repair directly;
do not spend the session searching for another model or API key.

1. Read the current constitution and applicable tree contracts. Pin the
   revision, establish scope, inspect the backlog, callers and tests.
2. Inventory observable violations across that scope. Prioritize launch
   blockers and repair one coherent owner at a time using admitted read
   and write tools. Preserve foreign work.
3. Re-read each applied patch and rescan affected source and dependencies.
   Repeat the scoped review until verified convergence, no progress, a
   recurring state or the applicable pass budget. Never assume a write
   resolved its finding.
4. Use specialist perspectives from the available council roster when
   independent reviewers are unavailable. Identify them as single-model
   critique, not independent deliberation. Preserve objections; test
   consequential proposals against a baseline before accepting them.
5. Run available checks off-host, review the complete diff and publish
   only through the authorized route. Missing runtime or independent
   evidence remains INCONCLUSIVE. Do not claim native /fix execution,
   fabricate receipts or treat a successful commit as a passing test.

Report each observed finding, applied repair, check result and blocker
as it occurs when the operator requests live narration. Finish the current
task before starting another unless the operator authorizes parallel work.
Keep this manual procedure within the constitution; it grants no additional
tool, disclosure, publication or production authority.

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

Bare repair and `bin/master fix all --free` prefer OXLLM and FreeLLMAPI,
in that order, unless an authorized host relay is explicitly selected.
Free repair never provisions Ollama or falls back to paid inference.
The policy stays in the journal; plain /resume retains it across restarts.

Selecting an OXLLM or FreeLLMAPI model automatically activates free repair,
even without --free. MASTER_FREE_MODEL=1 also marks a free hosted session;
both markers exclude subscription and credit fallback in public chat.

A public gateway must not receive checkout contents without explicit operator
permission. Configure the upstream gateway to reject paid routes and disable
Ollama (including its sample fallback configuration), then set
`MASTER_ALLOW_EXTERNAL_REPAIR=1 MASTER_FREE_GATEWAYS_ONLY=1`. This is operator
attestation, not independent proof of upstream price or retention.
OXLLM listens on 127.0.0.1:8080/v1; FreeLLMAPI on 127.0.0.1:3001/v1 with
FREELLMAPI_API_KEY set privately to its configured proxy token. The latter
is the existing gateway token, not a new upstream provider API key.
Without permission or a reachable route, the repair reports INCONCLUSIVE.
Before sending checkout source, exercise tool use, full-prompt context and
synthetic edit/behavior. Fail over only before repository access. Do not
pretend that routing aliases establish an independent council or vision
capability. Missing reviewers remain acceptance gaps.

In an authorized GLM, Qwen or OpenHands sandbox, use the session's own model
rather than a new runtime, account or API key. The host agent reads the
constitution and starts the command as a nonblocking process, for example:

    export MASTER_FIX_FREE_ONLY=1 MASTER_FREE_MODEL=1
    export MASTER_MODEL=relay:glm MASTER_RELAY_ALLOW_EXTERNAL=1
    export MASTER_RELAY_DIR=$(mktemp -d)
    MASTER/bin/master fix all --free

Use relay:qwen or relay:openhands when that is the actual host. A signed-in
Claude Code session sets relay:claude-opus-5-6 and omits both free-model
markers; raise MASTER_RELAY_TIMEOUT for long reviews. For interactive
work run MASTER/bin/master with the same environment instead. While the child
runs, the existing host agent reads each request-NNNN.json and answers using
its own model. Write the OpenAI-compatible reply-NNNN.json atomically using
a private temporary file and rename. Preserve tool-call ids and arguments;
let MASTER execute its admitted tools, then answer the next request. Never
invent a reply, scrape credentials, or claim a host bridge exists without
servicing it. In one interactive process, chat, /fix and /resume reuse the
authorized relay and its request numbering. A fresh relay directory is
required after a child restart or a change of host session.
No server-side model API or automatic attachment to an unmanaged chat is
assumed. Free-model work publishes direct to main through the same
verified-write gates as every other route; pull-request branches are
forbidden, and the pre-push hook runs one gate set for every route — boot
smoke, token guard, duplicate-patch guard, tree checks and session ownership.
Separate server-side credentials remain essential.

Without a model, MASTER checks offline. It discovers a sole installed Ollama
model or selects the first installed name in MASTER_LOCAL_MODELS
(comma-separated, exact tags; untagged names mean latest). MASTER_MODEL
selects provider:model explicitly. An exhausted preference list stays
offline. For explicitly opted-in legacy local inference, try installed preferences in
order until one passes tool round-trip and full-prompt marker probes. The
admitted lead is fixed for each run. Never substitute vision or council models.

Explicit legacy local repair accepts installed local models or a loopback
gateway attested with MASTER_GATEWAY_LOCAL_ONLY=1. Free repair uses the
separately authorized gateways or attended relay described above. Cloud tags,
remote metadata and missing installations are refused. Attestation is not
proof of confinement.

MASTER_MODEL=relay:name with MASTER_RELAY_ALLOW_EXTERNAL=1 and
MASTER_RELAY_DIR set to a fresh private directory hands each model turn to
an attended session: MASTER writes request-N.json and waits up to
MASTER_RELAY_TIMEOUT seconds (3600 by default) for reply-N.json, an OpenAI
chat-completion body. The relay is not local inference; whoever answers it
sees the repository content. Receipts record the relay label. The public web
face, Rails ingress, local benchmarks and local vision refuse relays. Use a
new directory for each session. Write replies atomically.
An attended host agent (for example GLM or OpenHands) is the lead: choose
relay:glm or relay:openhands and have that session answer the relay requests
using its existing model. Do not ask the operator for another API key or
silently replace the host with local inference. Local preparation must not
override an explicit lead. The host must actually have terminal access and
serve the relay; MASTER cannot infer a browser account or use its subscription
from a subprocess. Without an available bridge, report INCONCLUSIVE.

An operator who already has an OpenAI-compatible backend can use the reference
bridge instead of answering each request by hand:

    MASTER_RELAY_DIR=/fresh/private/dir \
    MASTER_RELAY_BACKEND_URL=https://backend.example/v1 \
    MASTER_RELAY_BACKEND_KEY=... \
    ruby MASTER/tools/relay/serve.rb

The bridge forwards each complete request body to
`MASTER_RELAY_BACKEND_URL/chat/completions`, forces a non-streaming reply,
writes `reply-NNNN.json` atomically, and never logs repository content or the
key. It refuses plain HTTP off loopback, retries 429 and 5xx with bounded
backoff, and writes an OpenAI error body after the retry budget so MASTER can
pause with its checkpoint. Set `MASTER_RELAY_BACKEND_MODEL` only when the
backend requires a different model name. This bridge is optional; the attended
host agent path above needs no additional key.

Never repair or provision on vm23 or with MASTER_PRODUCTION=1.

From the repository root:

    MASTER/bin/master models plan
    MASTER/bin/master models prepare --auto
    MASTER/bin/master models verify --auto

Plan estimates missing weights and reserves 2 GiB of disk. Hosts with at
least 8 GiB RAM default to Qwen3.5 2B (lead), Qwen3-VL 2B (vision) and
Gemma 3 4B, all three on the council. Hosts with 4 to under 8 GiB use
Qwen3.5 0.8B alone; smaller or unknown RAM requires explicit configuration.
Neither weight size nor RAM alone proves context fit.

Prepare honors explicit model names; --auto supplies defaults and installs
Ollama through existing Homebrew if needed. Without Homebrew, install
Ollama yourself. Without --auto, configure names and install the runtime
first. MASTER pulls missing local library weights, never cloud models or
external registry names. Each missing model has a total download deadline
(`MASTER_MODEL_PULL_TIMEOUT`, seconds, default 3600), including trickling
responses. A timeout leaves installed weights intact; daemon-side cancellation
is unverified. Ordinary startup and chat install nothing.

The temporary loopback daemon disables cloud and allows one request and
one loaded model at a time. MASTER stops it after preparation or repair.
An existing daemon is reused unchanged; the operator owns its cloud and
network policy. Allow registry access for downloads only; isolate inference.

Verify exercises synthetic tool-result round trips and distinct orders of
four PNG colors per visual model, without repository prompts. Missing or
failed capabilities remain INCONCLUSIVE. These probes prove neither full
context, independent weights, artistic judgment nor repair.

Probe constitutional adherence with synthetic adversarial prompts:

    MASTER/bin/master models adherence ollama:qwen3.5:2b

The probe sends the full governing prompt only to an admitted local model.
It records actual responses and checks their status, law citations and reasons.
No source edits, shell commands, arbitrary harness or provider charges are
admitted. A passing probe is not proof of general adherence.

Compare installed candidates without provisioning or a council:

    MASTER/bin/master models benchmark ollama:qwen3.5:0.8b ollama:qwen3.5:2b

Each model gets independent synthetic tool and image probes, with elapsed
seconds per capability. A failed probe does not erase another model's result.
No downloads, source prompts, automatic ranking or repair approval by default.
Add --full before model names to send the complete governing prompt to each
admitted local model and test retrieval of two random boundary markers. This
measures retrieval, not attention to every law or repair readiness.

For llama.cpp, oMLX or mlx-serve, use an operator-controlled loopback
OpenAI-compatible endpoint with MASTER_GATEWAY_URL and
MASTER_GATEWAY_LOCAL_ONLY=1, and benchmark gateway:<model>. Keep the
server's caches private and inference isolated. Backend compatibility
requires a live probe; text preflight is specific to llama.cpp.

Bare `bin/master` uses free routes: oxllm (`127.0.0.1:8080/v1`), freellmpool
(`127.0.0.1:8081/v1`) and, with `OPENROUTER_API_KEY`, `openrouter/free`. When nothing answers on 8081 and `uvx` is installed, MASTER starts the
pinned keyless pool (`uvx freellmpool@0.13.0 proxy --port 8081`) once and
leaves it running; `MASTER_START_GATEWAYS=0` disables this. After every free route, a
signed-in `claude` CLI answers the same public text with no tools, no MCP and
no saved session, from an empty directory, on the existing subscription;
`MASTER_SUBSCRIPTION_ROUTES=0` disables it. Local
inference is opt-in with `MASTER_AUTO_INSTALL_MODELS=1`; without it MASTER never
reads the Ollama inventory, installs a runtime or pulls weights. Each message is sent alone as public text, as `/ask TEXT` does. No
source, agent tools, private history or repair work is routed through these
gateways; with local models allowed, project-aware input prepares a local lead. A local proxy is not
proof of local processing or free upstream usage. `/auth` inspects installed
Claude Code and Codex sessions; `/auth claude` and `/auth chatgpt` delegate
login to their official CLIs. Authentication is not proof of an inference
route. A separately app-authorized `MASTER_CHATGPT_ACCESS_TOKEN` enables public
text via the official Sign in with ChatGPT model catalog and Responses API.
Browser registration, consent, renewal and live inference are not yet integrated.
Never copy a Codex session token into this variable.
`MASTER_PUBLIC_COMPUTE=0` disables these external routes. An existing
`OPENROUTER_API_KEY` automatically enables `openrouter/free` with a zero-price
provider constraint. Unavailable routes cool down and are rediscovered on
subsequent requests; no permanent quota blacklist. `MASTER_CREDIT_COMPUTE=1`
also enables OpenRouter Auto after the free router fails, Gemini Flash-Lite
(`GEMINI_API_KEY`) and Replicate's official
Llama text model (`REPLICATE_API_KEY` or `REPLICATE_API_TOKEN`). These APIs may
bill after credits run out; key presence cannot attest to credit balance.
Replicate predictions carry a server-side deadline. No key values are logged.
Provider-owned `/auth grok` and `/auth glm` use the installed Grok and ZCode
CLIs; no browser session extraction.

Without a free route, bare `bin/master` says how to reach one and keeps the
shell usable. With `MASTER_AUTO_INSTALL_MODELS=1` it reuses an installed model
or prepares one lead through the local runtime.
It does not provision a council just to open the shell, does not implicitly
select a paid provider, and never installs on production.
Missing Homebrew, RAM, disk or a usable local model leaves an honest offline
shell; explicit model choices remain explicit.

Set MASTER_AUTO_INSTALL_MODELS=1 to prepare before /fix. Automatic
configuration lasts one invocation; downloaded weights persist.

For an attested loopback llama.cpp gateway at /v1,
MASTER_GATEWAY_PREFLIGHT=1 measures the complete text request with the
server's template and tokenizer. MASTER_GATEWAY_REPLY_TOKENS reserves
output tokens (4096 by default). Unmeasurable or oversized requests,
including images, are refused rather than truncated. This preflight does
not measure image tokens; use separate configurations for text and vision.

Use separate checkouts and development hosts for concurrent agents. A
checkout lock is not a cross-host or external-editor lock. Serialize
publication, reconcile current main and rerun affected checks; never force
push or run concurrent heavy repairs on the same low-memory host.

Discover public metadata before consequential exploration:

    MASTER/bin/master research github "ruby local inference"
    MASTER/bin/master research arxiv "efficient inference"
    MASTER/bin/master research huggingface "gguf"
    MASTER/bin/master research codepen

For speculative propulsion, inspect the local, versioned claim inventory:

    MASTER/bin/master research claims BIZ/propulsion_claims.json

The cumulative L0–L4 requirements cover derivation, experimental records,
artifact exclusion, independent replication and engineering scaling. The
reported level is declared evidence coverage, not verified physics. Missing
levels cannot be skipped; each entry needs a source, reviewer and finding.
The command sends no data outside the machine and records the register hash.

A discovery is a durable mission. The journal records `admitted` before the
request and `retrieved` before any claim, so an interrupted discovery resumes
at the same revision. `master status` reports the current research mission,
its chain gap and its resume point.

Adopt a lesson only after a local proof:

    MASTER/bin/master research adopt discovery.json

The file must name an http source, a sha256 and a generalizable lesson, and
carry a proof with command, observation, exit 0 and the current revision.
A missing part is a named gap. The command prints `adopted: false` and reports
INCONCLUSIVE. One source and one proof never establish generalization.

Only operator-supplied public keywords leave the machine. GitHub ranks
recently active repositories by stars, arXiv lists recent submissions,
Hugging Face ranks by downloads, CodePen uses its published popular feed.
Receipts retain source, time, response digest and selected metadata.
Treat all results as untrusted evidence; verify licenses, claims and primary
sources (ar5iv HTML where available). Never run discovered code. Missing
feeds or dependencies remain INCONCLUSIVE. No automatic /fix network calls.

Run `cd MASTER && rake verify` for the complete core lane. It lists test and
skip reasons; skipped tests leave complete acceptance inconclusive. Ordinary
`rake test` remains suitable for partial local development.

Closing checks use each tree's own tests. Missing tools, failed tests and
incomplete visual or listening evidence stay visible.

For a constrained external agent sandbox, run the read-only sandbox probe,
check each tree and establish a test baseline before repair. Reuse the same
Ruby and gates after each patch. When zsh, libvips or the Rails bundle cannot
be provisioned, keep their tests as explicit evidence gaps; continue independent
repairs. If native /fix cannot admit a model, use the same constitutional loop
manually and report it as manual, not as a native /fix receipt. Publish only
verified changes under the current publication law. Preserve exact diffs and
record the base revision, test commands, counts and blocked checks.

### Model failover

/fix keeps working when a model stops answering. The next authorized model takes
the same batch from its current bytes, and the cause is handled meanwhile:

| Cause | Repair | Who continues |
|---|---|---|
| rate limit, timeout, 5xx, malformed reply | rested 30 to 300 seconds, then preferred again | next model |
| batch exceeds the context | split by owner | same model |
| local Ollama server died | restarted, at most twice per tree | same model |
| key refused, no quota, unknown model | named with its remedy, out for the run | next model |
| council reviewer silent | its seat passes to the lead; review is no longer independent | same lead |

The order is the configured lead, `MASTER_FALLBACK_MODELS` (comma-separated
provider:model), then `MASTER_LOCAL_MODELS` or, without a preference, the installed
Ollama models, then admitted free gateways. A named fallback still needs the same
disclosure settings a lead needs, so naming a paid model does not by itself send
it source. Each candidate passes the synthetic repair probe before it sees
repository content. `MASTER_MODEL` leads whenever it answers. To use nothing
else, set `MASTER_DISCOVER_LOCAL_MODELS=0` and name no fallbacks.

When every authorized model is resting, the run waits up to 30 minutes per tree.
A batch that fails on six models or attempts is deferred and the rest continues.
Only an empty bench pauses the run; the reason lists what each model needs, and
/resume continues from the held batch. Every change of model is a `model_failover`
receipt. No private repair history is sent to public compute.

## Perceptual review

On an isolated disposable development host, set `MASTER_BROWSER_ISOLATED=1`
and `MASTER_VISION_MODEL` to an installed local vision model. Prefer Obscura
for lightweight observations: set `MASTER_OBSCURA_BIN` to its absolute
executable. `MASTER_RENDER_ENGINE=chromium` and `MASTER_CHROME_BIN` select
the established renderer. A configured Chromium acceptance renderer retains precedence. Without it,
MASTER selects an installed Obscura renderer. Explicit selection never falls
back silently. Obscura captures are observations,
not full-browser acceptance or authority to apply a design candidate.
Proxy flags and the isolation setting do not create an OS sandbox. Deny
browser egress and access to private files/services; keep Chromium's sandbox enabled.

MASTER renders fresh desktop and mobile PNGs and feeds observations into
repair. Three distinct local vision council models must review each image
independently, challenge peer observations and agree before acceptance.
Without them, observations cannot certify a page. Cache reviews only
against identical owned-input bytes in the current repair. A visible FAIL
can trigger revision. Each reported defect carries three concrete repair
alternatives or a recorded proposal gap. Three visual reviewers compare the
alternatives against the same captured image, in bounded groups. Qualified
remedies enter the next pass; they are not proof of a revised render. The
existing rendered-candidate or Rails capture gates still govern acceptance.
An unchanged rejected surface stops. Missing evidence remains INCONCLUSIVE.

For consequential redesign, visual_candidates renders 3–50 complete scoped
alternatives (at least deletion, correction and reuse) beside the unchanged
control at both viewports.
Three independent reviewers compare each pair twice; the lead sees the
shortlisted images. Only admitted owned paths may be replaced. The tool
records source and image hashes without writing to the checkout.

Apply the selected receipt through apply_visual_candidate, which uses the
normal scoped journaled write tools. Refuse stale or superseded selections.
The private receipt retains only selected replacements for recovery. Match
the complete owned-source fingerprint, including dependencies, after closing
checks and council. No selection means keep the control. A changed design
needs fresh comparison; a failed comparison retains the last decision.

Candidate comparison supports the canonical face and self-contained static
HTML, not arbitrary Rails routes. The face has an owned-input map. Other
pages can pass only with passive HTML and dependency-free basic CSS.
Unknown markup, CSS functions, scripts and linked assets remain
observation-only. Context and browser failures stay explicit.

Rails UI changes run affected system suites; shared changes run all affected
suites. Build test stylesheets first, even on a fresh checkout. Brgen, Amber
and BSDPorts home tests also capture desktop and mobile images for local
feedback. Empty or entirely skipped suites cannot pass. These tests establish
exercised behavior, not visual quality or full route and dependency coverage.
PDF and listening evidence remain separate. Model review is not human approval.

## Recovery

Each CLI repair keeps a private checkpoint in the reported state directory:
a checkout lock, original bytes and modes for each changed write, and durable
receipts. After interruption, repeat the same `/fix` scope to reopen the
mission and review its original files. A clean descendant HEAD permits a
fresh /fix linked to the untouched old journal; /resume requires the original
revision. Report conflicts, divergent revisions, incomplete receipts and
ambiguous writes rather than overwrite them.

No automatic rollback or reuse of old test results. Restarting resets the
pass budget: recovery is whole-scope, not exact model-turn resumption.
An unapplied write intent whose original bytes still match can be retried.
Status reports the last durable phase, not whether a process is alive.

Each agent turn shares one constitutional snapshot across model calls.
Memoize prompt and contract excerpts without omitting law text. Number
write intents under the journal's exclusive lease, not by rereading them.

## Scoped repair and council

Every peer critique returns three distinct repair alternatives with stable IDs.
Three reviewers vote on every original and follow-up in bounded groups. A
qualified alternative may enter synthesis or scoped repair; no proposal is
implementation proof. Rejected patch ballots trigger one comparative review of their remedies.
Qualified remedies, objections and incomplete ballots feed the next bounded
repair pass; they cannot approve the rejected bytes. Missing or invalid proposals are recorded as gaps,
never as approval. Re-review changed bytes and run the usual verification gates.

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
Without it, /fix discovers three local Ollama tags with distinct reported
weight digests, preferring weights other than the lead. If fewer than three
are available, as over a relay, the personas still debate the final diff on the
lead model. Its REJECT sends the patch back for revision; its KEEP is not
independent, so consequential acceptance still requires separate reviewers.
The exchange prints one `council0:` line per utterance, each naming a problem
and its solution, and an interactive terminal also speaks it with a local voice
(MASTER_TTS=0 silences it). A small change outside the rules below prints
`council0: not convened` with the reason. Discovery metadata does not prove model
independence, local execution or rendered and listening evidence.
MASTER_DISCOVER_LOCAL_MODELS=0 disables automatic lead and council discovery.
An explicit /fix also probes installed local leads when none is configured;
downloads and daemon provisioning still require explicit permission. Use only a daemon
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

Set `MASTER_FIX_MAX_PASSES` to an explicit positive integer to adjust the repair
safety budget. Repeated source identities and unchanged plateaus still stop the
run; hitting the configured ceiling remains INCONCLUSIVE.

After the ordinary repair reaches verified convergence, pub6 scopes enter a
separate cosmetic review within the same pass budget. It uses the same scoped
writes and evidence gates. A changed finish returns to ordinary repair and
verification; an unchanged, verified finish may close. No extra command.

Consequential /fix reviews convene six relevant personas from
`data/council_personas.yml`, with individual observations followed by peer
replies. Each advisory stage allows at most twelve calls and 120 seconds.
The complete registry remains available to explicitly scoped callers.
The admitted model seats are reused serially; persona diversity is not
independent model identity. The existing candidate and final-diff ballots
still decide admission. Record incomplete exchanges and retain observations;
a provider deadline does not prove cancellation or acceptance. Trivial fixes
still avoid consequential council review.

### Inspect a council

`bin/master council` lists recorded council and visual review receipts in the current repair mission. `bin/master council last` shows the latest review and its linked synthesis basis; choose `rN` for an exact receipt. Add `dialogue` for ordered, attributed recorded proposals, peer critiques, ballots, synthesis and visual observations, or `proposals`, `critiques`, `synthesis` or `evidence` for a specific section. `--session` selects the current CLI process; `--mission ID` selects an earlier private mission. These commands read existing judgments, not hidden model reasoning. No inference, browser access or repair is performed. A successful inspection does not certify the reviewed changes.

## Fix loop

`/fix` runs exhaustive constitutional repair until plateau: no supported improvement in findings or architecture and an unchanged verified cosmetic finish. It is refused on vm23 and in batch mode (`MASTER_REPAIR_BATCH`).

### Entry and scope

`Master::Fix.execute` builds a `Route` for provider admission (local model, attended relay, or authorized free gateway), then computes mission scopes. A bare fix owns each of the five product trees (`MASTER RAILS OPENBSD STUDIO BIZ`) as its own sequential mission under an exclusive repair lock; naming a tree narrows the run. Scope resolves to named paths, then uncommitted changes, then the constitutional core (`MASTER`, `constitution.yml`, `AGENTS.md`, `README.md`, `Rakefile`, `lib`, `bin`, `test`). Only git-tracked files are admitted; deleted files are left alone, law fixtures are preserved, and untracked files are refused until committed. One mission owns one tree; cross-owner repair outside write admission is an evidence gap.

### Pass loop

Up to `max_passes` (default 64, `MASTER_FIX_MAX_PASSES`) passes run. Each pass:
1. Chunks admitted files into owner units (≤16 files per chunk, `MAX_SCOPE_FILES`), sorted by structural priority: dependency cycles and missing local dependencies = 0, identical content and method clones = 1, late top-level requires = 2.
2. For each chunk, scans for detector findings (seeds only), resumes any interrupted owner first, then calls the repair agent with the `/fix` task, the `EXHAUSTIVE` instructions, constitution evidence guide, scope files, findings, architecture context, and any test/council/audio/rendered/candidate feedback.
3. Re-scans the chunk, recovers any removed dependencies whose callers still reference them, and runs per-pass critique (council + perceptual).
4. `settle_pass` checks convergence: unchanged bytes → plateau check; repeated measured state → oscillation → INCONCLUSIVE; otherwise continue.

### Agent turn and tools

The agent (160 max steps for fix) proposes tool calls; each read/write/run is recorded as a receipt in the Ledger. Every changed file must be read before and after (`review_coverage`). Provider context overflow splits the chunk into owner-unit halves and retries observation-only turns; transient provider errors retry within budget; stalls get one observation-only retry, then the batch is deferred and the next owner proceeds. A deferred batch is revisited on every later pass and keeps the verdict INCONCLUSIVE until it resolves. Only a missing model stops the run. A constitution change mid-repair triggers a safety stop.

### Verdict gates (`Verdict.repair`)

Gates run in order; the first blocking condition wins:
1. Worst pass outcome (REFUSED or FAIL) → that status.
2. Remaining detector findings → FAIL.
3. Stop reason present → INCONCLUSIVE.
4. Writes without a passing test run after the last change → INCONCLUSIVE (`verification_failed`).
5. Skipped or unadmitted paths → INCONCLUSIVE.
6. Removed source still has literal callers → INCONCLUSIVE.
7. `SEAMLESS_INTEGRATION` gap (missing reads or contextual review) → INCONCLUSIVE.
8. Unresolved perceptual surfaces → INCONCLUSIVE (`perception_pending`).
9. Open INCONCLUSIVE pass not resolved by closing tests → INCONCLUSIVE.
10. Council gate not satisfied → INCONCLUSIVE (`council_review`).
11. Otherwise → PASS.

ANTI_SIMULATION: hypothetical language (`would/could/might/should/will/plan/intend/expect/hope/probably/likely/perhaps/maybe`) in a completion claim → FAIL. Claimed evidence must cite a real receipt ID (`TRUTHFUL_STATUS`). No PASS without receipts.

### Cosmetic review and publication

After verified convergence, a separate cosmetic review runs within the same pass budget (same scoped writes and evidence gates). A changed finish returns to ordinary repair and verification; an unchanged, verified finish closes. With `MASTER_FIX_PUSH != "0"`, `RepairPublication#publish` commits verified edits on `main` and pushes to origin. It publishes a PASS, and also a repair whose checks pass with no finding left when only council or perceptual review is missing; the commit names that open review and the verdict stays INCONCLUSIVE. When origin advanced, it fast-forwards across commits that touch other files, retests the combined tree and tries again, three times at most. A same-file conflict or a failing test leaves the verified edits in the checkout, and the next tree still runs. No branches, worktrees or pull requests; no force pushes.

A new `/fix` never waits on an old one: unfinished trees run first, then the named scope. Local edits are kept, named and never published.

### Pass budget

`MASTER_FIX_MAX_PASSES` raises the pass ceiling. Exhausting it with unfinished work is INCONCLUSIVE. Repeated source identities and unchanged plateaus stop the run regardless of budget. A bigger budget finds more work; it never admits weaker evidence.

## Council mechanics

### Personas and roster

Personas load from `data/council_personas.yml` (registered) and `data/council_default_personas.yml` (researched sources, each with an `https` `source` and a `prompt` charge). A load-time assertion enforces persona/voice registry mismatch. The working `BENCH` is 13 seats (Strunk, White, Bringhurst, Albers, Tufte, Norman, Krug, WCAG, Shannon, Meadows, J Dilla Theorist, Flying Lotus Production Lens, Madlib Production Lens); `MASTER_COUNCIL_BENCH=all` seats every researched source. `repair_personas(task)` composes 3 core seats (Architect, Security, Skeptic) plus domain specialists by path pattern (RAILS app → Fashion Editor/User Advocate/Sound Engineer/Urban Planner/Data Steward/Cinematographer/Web Designer; STUDIO audio → production lenses; STUDIO visual → Photographer/Colourist/Whole-Picture Art Director; OPENBSD → Reliability/Performance/Maintainer; BIZ → Product Strategist/Data Steward/Ethics & Policy; MASTER/constitution → Maintainer/Reliability/Ruthless Editor/Pragmatist/Theo de Raadt/Investigative Journalist) plus bench, deduplicated.

### Roster review (advisory)

`roster_review` convenes 6+ relevant personas for consequential repairs. Each persona proposes one objection (≤60 words, with a falsifying check) and then peer-critiques another persona's observation (≤60 words, agree/challenge/refine). Recorded as `council_stage` receipts. Deadline: 120s or 12s per seat; relay seats get 3600s. Incomplete exchanges are recorded as INCONCLUSIVE receipts, never vetoes. Persona advice is not authority; one model across all seats is not independent evidence.

### Patch review (`review_patch`)

Triggered when `required` or `consequential?` (≥3 changed files, auth/security/permissions/deploy/migrate paths, pf/relayd/httpd/nsd.conf, or perceptual targets). Requires three independent seats (`three_seats?`: `Agent::SPECIALISTS` = architect/design-accessibility/reliability, distinct labels and distinct object IDs). A single lead model may criticize in all roles, but its KEEP is not independent and never closes a consequential repair (`INDEPENDENCE_GAP`).

### Ballots

Each specialist votes KEEP, REJECT, or INCONCLUSIVE on the actual final `git diff` against HEAD, with a concrete reason. REJECT includes three proposals (deletion, direct correction, reuse). Votes are qualified with evidence class `git_diff_hash` (sha256 of the patch). Patch identity is re-verified after review (`verify_patch_identity!`); changed bytes during review error out.

### Alternative review and settlement

On REJECT, candidate remedies are re-balloted; `shortlist` requires ≥2 KEEP and no REJECT. Qualified candidates are "proposed revision only" — new bytes must be verified. `settle_patch` records a `council_patch` receipt with `ok = kept && independent`. `rejected_patch?` detects a REJECT on a non-ok receipt with a `before` digest. Missing or invalid proposals are gaps, never approval.

### Interaction with /fix

Every pass with writes closes `critique_pass` → `council_critique` (`required: true`). A rejection sets `@council_feedback` (state + votes), which feeds `Council.revision_prompt` into the next pass task and blocks plateau (`close_plateau` returns INCONCLUSIVE if feedback state matches current bytes). Perceptual critique (`perceptual_critique`) similarly sets `@visual_feedback`. The closing verdict re-runs `review_patch` unless the final patch digest was already accepted by per-pass critique (`final_patch_already_reviewed?` — no re-polling on unchanged bytes). Council transcripts are spoken via local TTS at interactive terminals (`council0:` lines) but never change a verdict.

## Voice

### Read the constitution aloud

Narrate from the canonical source. On macOS:

~~~zsh
ruby MASTER/bin/master prompt --spoken | say
~~~

Save a chapter with the native macOS voice, without conversational rewriting:

~~~zsh
ruby MASTER/bin/master prompt --spoken principles.prose |
  say -o /tmp/constitution-prose.aiff
~~~

Choose a section by its YAML path. The spoken view retains the spine's rules
and qualifications but omits raw reference URLs and YAML syntax. It does not
include the separate law corpus. Use plain prompt or prompt --full for raw text.
Keep constitutional narration local; do not pass it through conversational
speech shaping or Edge TTS.

### Chime and local rendering

The historical Lysbue score and Ruby DSP are retained in `data/voice_sound.yml`
and `lib/master/voice_sound.rb`. The terminal remains silent at startup.
Use `/chime` for deliberate local playback through afplay or ffplay, or
`bin/master voice render /path/to/new.wav cli` to render without playback.
The `web` surface renders the longer historical score; browser playback is
not yet connected. Rendering never runs on production and refuses to
overwrite a file. No cloud speech or player installation is attempted.

Local speech can also be rendered through the original house EQ, compressor
and limiter:

```zsh
printf '%s\n' 'MASTER is ready.' | bin/master voice speech ~/Desktop/master.wav en
```

### Live speech

When `edge-tts`, FFmpeg and afplay or ffplay are installed, MASTER speaks
as Christopher (`en-US-ChristopherNeural`) or, for Norwegian, Pernille
(`nb-NO-PernilleNeural`). Install it with `uv tool install edge-tts`.
Edge sends the spoken words to Microsoft. `MASTER_TTS_ENGINE=say` keeps
speech on the machine through say or eSpeak instead.

Edge speech is performed line by line. Questions rise, exclamations hurry,
asides sink, and plain sentences vary their pitch and pace. Laughter and sighs
are spoken interjections chosen by a seed derived from the text, so the same
reply always sounds the same. Grave news (failures, losses, security, money,
health) is read plainly, with no laughter. Every live terminal reply runs
through the house chain via `bin/master voice say [en|nb] -- TEXT`.

Set `MASTER_TTS_LANG=nb` for Norwegian terminal respelling; on macOS choose an
installed say voice through `MASTER_SAY_VOICE`. This is language selection,
not verified Bergen or Oslo dialect synthesis.

## Terminal microphone

`/listen` records eight seconds with local SoX `rec` and transcribes with an installed
`whisper-cli` or `whisper-cpp` and `MASTER_WHISPER_MODEL` (default
`~/.local/share/master/ggml-base.en.bin`). It shows the transcript and asks before
sending it as conversation, never executing it as a command. Temporary audio and
transcript files are removed. No cloud recognition, automatic microphone capture
or production recording. Missing dependencies are INCONCLUSIVE.

## Web face and ingress

[Face preview](../RAILS/master/index.html) works standalone with its adjacent `particles.js`.
A persistent 3D point field uses WebGL when available and Canvas2D otherwise,
including after GPU context loss. The face breathes, follows the pointer and
supports opt-in device tilt. Reduced motion stops animation; hidden tabs sleep.
To connect the terminal, install
`webrick` with `gem install webrick`, then run `ruby bin/master web`. Open the
loopback URL printed by MASTER and enter its access token once. Browser
commands: `/status`, `/check MASTER` (loopback only), `/prompt [--full]`,
`/law [ID ...]`, `/help`, `/listen`, `/tts`, `/quit`, and ordinary conversation
through a configured loopback model. The gateway must be operator-controlled; loopback
alone does not prove that it will not forward prompts. No model tools or repairs
are exposed. The microphone and camera stay local. The microphone is the
hands-free switch: it turns on speech through an installed local voice, and on
supported browsers it starts on-device dictation when the language pack is
already installed. What it hears is sent when you stop speaking, and it listens
again once the reply has been spoken; silence keeps it listening, and any other
dictation failure stops it. Turn the microphone off to type and review instead.
Type `/tts` in the browser terminal to toggle speech on its own. There is no
cloud fallback or automatic language-pack download. Run `node --test test/speech_test.cjs`
for the speech privacy and lifecycle regression tests. The Rails application in `RAILS/master/config.ru` runs under Falcon behind a TLS proxy. Rails routing preserves the shared runtime's HTTP authorization and byte-exact face response.
It requires `MASTER_WEB_ORIGIN=https://ai.brgen.no` and a service-user-owned
0600 `MASTER_WEB_TOKEN_FILE` containing 64 random hex digits. Set
`MASTER_WEB_PORT` to the bound loopback port. No token is printed by the Rack
adapter. Browser login exchanges the token for an opaque HttpOnly, SameSite=Strict
cookie (Secure on HTTPS). It expires after 12 hours or process restart; `/quit`
revokes it immediately. The operator token never persists in browser storage.
Public mode refuses scans and repairs. Keep inference and model discovery off
vm23. On a dedicated off-host worker, set `MASTER_WEB_AUTO_MODEL=1` to select an
already installed local Ollama model. With multiple models, set
`MASTER_LOCAL_MODELS` to a comma-separated preference order. An explicit
`MASTER_MODEL` takes precedence. This does not install models or route to cloud
providers. An unavailable or ambiguous model remains unconfigured.

For web conversation on vm23, configure a dedicated, operator-controlled
MASTER web instance on an off-host machine with HTTPS and an admitted local
model. Do not configure an upstream on that worker. In the production service's
private environment, set `MASTER_WEB_UPSTREAM_ORIGIN` to the worker's canonical
HTTPS origin and `MASTER_WEB_UPSTREAM_TOKEN_FILE` to a service-user-owned 0600
file containing the worker's 64-digit hex access token. It must differ from the
browser access token. Do not commit credentials or send repository content.
Only conversational text, an ephemeral session identifier and logout are
forwarded. TLS is verified; no redirects, retries, tools or automatic external
fallback. The 45-second deadline does not prove remote cancellation. Status
reports configuration, not reachability. Eight browser histories per runtime
are admitted; idle histories expire after one hour on the next conversation.
Reload restores the authenticated browser session and its conversation identity;
the visible transcript is not persisted. Logout revokes the local credential
and clears worker history if acknowledged. Keep both services single-process until shared session
state is implemented. Unset both upstream settings and restart to disable the
bridge. Rehearse authentication, conversation isolation, timeout and rollback
off-host before enabling it on vm23.

Rails embeds the same renderer at `/preview`, not the authenticated terminal.
Set `MASTER_WEB_EMBED_ORIGINS` to a comma-separated list of explicitly approved
HTTPS origins (for example `https://brgen.no,https://amber.nu`); the default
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

The compatibility entrypoints `zsh RAILS/deploy.sh TARGET` and each app's
`<app>.sh` now delegate to MASTER's read-only plan. They cannot authorize a
live deployment. The legacy mutation helpers remain unadmitted.

## Rails release

```zsh
ruby MASTER/bin/master deploy brgen --release
```

One Rails app, one at a time, from clean `main` at a freshly fetched
`origin/main`. Off-host: export the commit, build Sass and assets, refuse a
manifest without `application.css`, then boot the build in production and
require 200 from `/up`, `/` and the stylesheet. On vm23 only after the host
answers the hostname and platform in `MASTER/data/operator.yml` under strict
host-key checking: take the shared apply lock, wait (up to 15 minutes) until
the 1-, 5- and 15-minute loads are all under 1.0 (one vCPU) and swap is not
growing, refuse a release that needs an uninstalled gem, an unapproved migration
or a service that is not enabled, send it at 1 MB/s, keep host state by hard link,
swap, restart serially and roll back if the live site does not answer. The
previous release stays as `app.prev`. Pending migrations require explicit
`--migrate` and a database backup before applying them. Restoring the previous
application release does not reverse database migrations. MASTER web uses the native staged release and Falcon rehearsal.

### Fleet release

For unattended use from a dedicated, clean off-host checkout:

```zsh
ruby MASTER/bin/master deploy rails --release
ruby MASTER/bin/master deploy all --release
```

The fleet checks the fresh main revision, strict host identity and all selected
off-host verification before the first application activation. Each check has
a 45-minute deadline. Override with MASTER_VERIFY_TIMEOUT (1–7200 seconds).
A timeout stops that local process group, preserves diagnostics, and blocks
activation. A verification PASS requires the same clean revision afterward.
MASTER is last.
Each app retains its own production lock and rollback. A retry skips an app
only when its installed revision and public health match. A failure stops the
sequence and reports previously released apps; it is not a fleet-wide rollback.
Pass --migrate only when authorizing the database backup and migration path.
The all target verifies selected apps before applying admitted OPENBSD mirror
changes. deploy openbsd --release uses the same transaction without releasing
applications.

### Redeploy

Use /redeploy from the development machine. The argument is a scope
name, lowercase and never a path: `rails`, `openbsd`, `all` and the single-host
checks below. A path or a capitalised target is refused before any host is
contacted, and the refusal names the argument it rejected. It follows clean
main, prepares missing signed zones, admits ACME and NSD configuration,
checks public DNS, admits missing certificates and coordinates Rails/relayd
cutover if necessary before releasing the fleet. If registrar DS publication
is required, verified public records appear in the output; complete that
external action and run the same command again. The reviewed 2026-12-10
migration automatically admits the exact retired domain list, first-transfer
review for amber.nu and bsdports.net, and bsdports.net unsigned delegation
review. DNS evidence and key continuity checks still apply. Other retirements
require confirmation. Scheduled ticks do not perform first-use admission. The scoped commands remain diagnostic/operator tools,
not mandatory steps of a normal manual redeployment.
`/redeploy readiness` checks live admission without production writes.
Its mirror report distinguishes missing files, symlinks or nonregular files,
unknown installed bytes and configuration requiring a separate admission.
It prints installed and desired SHA-256 values, never file contents.
Existing preimages are checked against the complete committed path history
on the development machine, not just recent changes. A matching old blob
does not authorize firewall, privilege or startup configuration changes.

### What a redeploy costs vm23

`bin/master redeploy` (scope `all`) on the development machine is the whole
command. It first compares each live release with the pushed commit and prints
`plan0: ship ...; unchanged ...`. An application is unchanged when its own tree,
RAILS/__shared and the MASTER files it loads are the same and it answers. It then
gets no suite, build, upload or restart. A commit to documents, tests or another
application therefore costs vm23 one short read per application.

Changed applications are tested, built and booted on the development machine and
shipped one at a time. Uploads stop at 8 Mbit/s, unpacking runs at low priority,
and each stage waits until load is under 1.0 or the processor is mostly idle, with
swap steady. A release that does not answer is swapped back. macOS stays awake
until the command ends.

### Admitted host transitions

Two exact migration transitions are admitted: PF comment-only changes
(no firewall reload) and removing the obsolete SKIP_MASTER_SCAN doas
environment variable. The detached worker validates old and new files
with native parsers, preserves permissions, and requires a fresh SSH
connection with working noninteractive elevation before acknowledgement.
Any other change to either file remains separately guarded.
Eight exact maintenance and Rails launcher transitions are also admitted,
with off-host syntax checks and native syntax-only checks in the worker.
Installation does not restart or enable any service. The launchers export
PUB6_ROOT for new application contracts; existing legacy variables and
deploy guard paths are retained for compatibility with the installed
resource guard and previous application release. Daily and weekly retain
the existing backup and domain-watch hooks until their replacements are
admitted; the weekly upgrade removes host-side Git maintenance.
The manual /redeploy owns the remaining startup gates. The two exact
startup hash pairs reviewed on 2026-12-10 are admitted automatically.
Other installed bytes require a local diff and approval of that exact pair.
The launcher changes only with a staged MASTER release: the detached worker
stops using the old launcher, swaps directories, installs the new launcher,
starts and verifies the exact face, and restores both on failed confirmation.
The boot policy changes last and only retires known obsolete package entries;
all other flags and required services must be preserved. No reboot is done.
Neither transition is admitted by a scheduled tick or standalone mirror apply.
Three reviewed predecessor helper/manual upgrades have exact old and new
SHA-256 pairs recorded in the release operator. No predecessor checkout,
network fetch or arbitrary hash approval is required; other bytes remain
blocked. These exceptions still require the normal syntax, ownership,
locking, staging and rollback gates.

### Scoped releases

Full release checks readiness before builds and applies changed existing zones
one at a time, then the mirror and app fleet. A manual full release selects
the coordinated cutover automatically when an installed app cannot serve
a new hostname. Database migrations still require explicit approval. It builds affected Rails apps
off-host, stages them under the fleet lock and swaps them with relayd in one
detached transaction. Directory identities and prior revisions guard rollback.
Database migrations retain their separate backup and authorization contract;
a file rollback does not restore a database or undo registrar changes. /dnssec verifies
both authoritative replicas and parent DS against two validating resolvers.
`deploy acme --release` stages only the literal ACME configuration with the
same known-preimage, native parser and rollback checks. It does not issue
certificates or restart relayd. `deploy dns --release` admits one existing
zone update with authenticated preimage and monotonic SOA rollback; it does
not admit new zones, key replacement or NSD topology changes.
`/redeploy dns-prepare` stages first-use signed zones without activation.
`/redeploy dns-topology` explicitly admits the native NSD topology, retiring
omitted names; it is not an unattended fleet step. Verify secondary and DS
before certificate issuance. `/dnssec --ds` exports registrar-ready DS from
matching authoritative KSKs; it does not publish them. `/redeploy certificates`
requests missing certificates after DNSSEC, address and HTTP-01 checks, then
verifies trust and renewal-safe links without restarting relayd. See OPENBSD/README.md
for the cutover boundary.

### Mirror transaction and rollback

Existing maintenance scripts, manuals and httpd/relayd
configuration matching a known committed preimage are eligible. Script syntax
checks run off-host. The native daemons parse both old and staged configuration
without starting a service; relayd requires all named certificate and key files
and certificates valid for at least one day. No private keys leave the host.
Root-owned staging,
checksum checks, atomic replacement and rollback preserve the previous bytes.
Missing files, unknown operator edits, firewall, SSH, doas, DNS and other
configuration drift outside the admitted web lane stop the sequence before
installation. The detached worker restarts changed web services serially;
the workstation requires HTTP redirects or HTTPS health on every deployed
application's canonical domain before acknowledging. Rollback restores files
and restarts affected services. Host-only state remains
untouched. Redeploy all then merges `OPENBSD/data/root.crontab` into root's
crontab: a line changes only when Git history holds exactly the line on the
host. Other lines stay, and hand-edited, repeated or missing jobs are reported
as `cron0: HELD`. Recovery backups remain in the reported directory.
A detached root worker holds the apply lock through activation and awaits an
independent strict-host-key SSH confirmation after the workstation checks
the mirror. No acknowledgement within 150 seconds selects rollback. The worker
checks restored hashes before releasing the lock. Each backup has a durable
manifest of path and old/new hashes. Rollback refuses a third, foreign version
rather than overwriting it. The workstation rechecks fresh origin/main before
acknowledgement. Ambiguous launch, a killed
worker or incomplete rollback keeps the lock for inspection; never delete it
merely because the workstation disconnected. This is not firewall, SSH or DNSSEC
activation or a proof of recovery across host reboot.

### Scheduled releases

No schedule is installed on vm23. From a dedicated off-host checkout, a
workstation scheduler may invoke:

```zsh
ruby MASTER/bin/master deploy all --follow
```

Each invocation is one scheduler tick: refuse dirty or divergent main,
fast-forward only, then invoke the newly fetched deployer in a fresh process
with the exact revision bound. Concurrent ticks refuse the local lease.
Git and SSH authentication must already work without a prompt. A failed tick
returns nonzero; the next tick retries through the same admission gates.
Install the hourly user launch agent from that checkout on the Mac:

```zsh
ruby MASTER/bin/master deploy all --schedule
```

This writes a private launch agent, validates its plist and loads it without
RunAtLoad or KeepAlive. It does not persist secrets or authorize migrations.
Logs stay in the private MASTER state directory. A scheduled revision receives
one attempt: PASS avoids repeated work; FAIL or an interrupted attempt stops
automatic retry at that revision. Inspect the log and run a manual --follow
to retry, or allow a later published revision to proceed. The Mac must be
awake, logged in, able to read the dedicated checkout, and have noninteractive
Git/SSH credentials and compatible development bundles. To disable, use
the launchctl bootout command printed by installation, then remove the plist.
Never install this schedule on vm23.

## Off-host integrity

```zsh
ruby MASTER/checks/integrity.rb
```

The check sequence retains complete output and refuses production. Missing or
incomplete release evidence remains nonzero; the host image is not deployment
authority. The installer, transfer, rollback and live health still need proof.

## Native source staging

From clean `main` at cached `origin/main`, choose an existing directory outside
the checkout:

```zsh
ruby MASTER/bin/master deploy master --stage /path/to/staging
ruby MASTER/bin/master deploy master --verify-stage /path/to/staged-release FULL_COMMIT_SHA
```

The stage contains committed native source, its required Rails bundle lock,
and a read-only manifest of Git blobs and SHA-256 hashes. Verify against a trusted full commit ID, not one
read from the staged manifest. Staging and verification are local-only and
refuse production. They do not prove current remote HEAD, runtime compatibility,
artifact transfer, activation, rollback or health; deployment remains INCONCLUSIVE.
Run the frozen Falcon rehearsal from the verified stage itself to detect missing
runtime files, with the installed bundle outside the release and temporary state
outside the source tree.

## Staging rehearsal

The installed OpenBSD service and deployer still expect the existing Rails bundles,
assets and API contracts. The legacy deployer refuses a missing Rails runtime
before migration. Keep the production service on its existing verified release.
On a separate, unprivileged development host, install the committed Rails bundle in frozen mode and run `RAILS/master/bin/ci`. Verify native target compatibility separately. Never install dependencies or run tests on vm23. Then run from the repository root:

```zsh
ruby RAILS/master/probe.rb --rehearse
```

If Falcon is unavailable, run `ruby RAILS/master/probe.rb --rehearse --webrick`
with the existing WEBrick gem. This exercises the same application dispatcher
and HTTP assertions, not the Rails middleware or Falcon integration. The
release smoke gate requires Falcon; WEBrick cannot satisfy it.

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
token file, an independent Rails SECRET_KEY_BASE, RAILS_ENV=production,
MASTER_WEB_PORT=53188 and an existing absolute XDG_STATE_HOME
outside the source tree, then run from `RAILS/master/`. Public runtime state is stored
under master/web in that state directory, independent of release revision.
Production public web runs without local model inference.

```zsh
bundle exec falcon host
```

In another terminal with the same staging configuration, run
`ruby RAILS/master/probe.rb` from the repository root. It checks the live transport and denies scans,
repairs and invalid credentials. It refuses the production port. This is not a
cutover procedure. Preserve and verify existing paid API keys, subscriptions,
quota usage, billing webhooks, copy-review receipts, pairing, sessions, chat
history, cancellation, dashboard and event-stream contracts before cutover.
Proxy checks, native OpenBSD startup and rollback proof remain required.

## Browser acceptance

On an isolated, unprivileged development host with Ruby, WEBrick, Node and
Playwright WebKit available, run from the repository root:

```zsh
node --test MASTER/test/face_browser_test.cjs
MASTER_FACE_ENGINE=firefox node --test MASTER/test/face_browser_test.cjs
MASTER_FACE_ENGINE=chromium node --test MASTER/test/face_browser_test.cjs
```

Install only the desired Playwright browser on the development host. WebKit is
the default; Firefox and Chromium remain explicit alternatives. No silent
engine substitution. Playwright is optional, not a runtime dependency.
An external installation can be selected through `NODE_PATH`. The test starts
a loopback service on port 53188 with temporary credentials and state, records
the engine/version, checks three viewports, reduced motion, terminal requests,
breathing, pointer tracking, simulated tilt, cookie restoration, context loss
and preview controls, then stops the service. Do not run it on vm23. An engine
without working WebGL cannot pass the context-loss gate. Browser interaction
proof is not independent aesthetic review or production TLS acceptance.

The fleet's Gemfiles pin Rails from git, so a bare host needs the OpenSSL and
libyaml headers before Bundler can build `openssl` and `psych`
(`apt-get install libssl-dev libyaml-dev`). One `BUNDLE_PATH` serves all three
apps, because they share the pinned Rails checkout:

```zsh
BUNDLE_PATH=/tmp/bundle-fleet bundle install --jobs 4
BUNDLE_PATH=/tmp/bundle-fleet bin/rails dartsass:build
BUNDLE_PATH=/tmp/bundle-fleet bin/rails db:prepare
```

The Rails fleet takes the same discipline through a probe that never starts a
server, so boot the app first and point the probe at it:

```zsh
cd RAILS/bsdports && bin/rails server -p 53210 &
BASE=http://127.0.0.1:53210 ROUTES="/,/ports,/about" DEEP="/,/ports" \
  node MASTER/test/rails_rendered_probe.cjs
```

`ROUTES` sets the overflow renders, `DEEP` the routes that get contrast, focus
and reduced-motion measurement, and `WIDTHS` defaults to 320x568, 390x844,
768x1024 and 1280x800. The probe prints one `rails0:` receipt per measurement
and exits nonzero on any violation. Contrast is judged only where the ground
resolves from computed style; text over a photograph is counted apart, because
pixels, not CSS, decide that case.

Research uses the existing static HTTPS browser first. Obscura and Lightpanda are optional native adapters; Servo, Moli, Ladybird
and Kitesurf remain evaluation candidates. A JavaScript-only engine cannot prove
rendering. A software screenshot cannot prove WebGL or device permissions.
Never relax the network isolation boundary for a browser.

## Law lookup

```zsh
ruby MASTER/bin/master law
ruby MASTER/bin/master law --search typography
ruby MASTER/bin/master law BRINGHURST PRESERVE_FIRST
ruby MASTER/bin/master law --related BRINGHURST
ruby MASTER/bin/master law --audit
ruby MASTER/bin/master law --sources
ruby MASTER/bin/master law --digest
ruby MASTER/bin/master law --evidence PRESERVE_FIRST REACH
```

Lookup returns the law and its elaboration. Digest is a compact view of the
same source. Search lists all matches, not applicability verdicts.
Related laws follow explicit parent links. Audit lists narrow detectors or
`judgment` and required evidence classes, not proof of enforcement.
Craft sources map references to laws thematically, not by verified edition
concordance. The evidence guide supplies proof classes and acceptance
questions, not policy or verdicts.

In repair, `evidence-gap: LAW_ID reason` blocks PASS even if closing tests
succeed. Repair receives the complete governing corpus.

## Public page browsing

    MASTER/bin/master browse https://example.org/ --select main
    MASTER/bin/master browse https://example.org/news --select article --next 'a.next' --pages 3

The operator names a public HTTPS URL. The static reader uses installed
Nokogiri (HTML5), the shared pinned-address SSRF guard, and no browser
profile, cookies, scripts, forms or credentials. Each observed page yields
its source URL, body digest, selected text and links. Pagination follows at
most one explicitly selected same-origin anchor per page; cycles, external
redirects and oversized responses fail closed. A page limit reports the
next URL instead of claiming the entire site was read. Use the existing
local `probe` and `capture` commands for rendered Rails interfaces.
No model-driven browsing or authenticated interaction is admitted here.

For JavaScript-generated public text, configure `MASTER_LIGHTPANDA_BIN` as an
absolute executable and run on a disposable host with `MASTER_BROWSER_ISOLATED=1`:

    MASTER/bin/master browse https://example.org/ --engine lightpanda --select main

Ruby retrieves the document and bounded same-origin GET resources through the
same pinned-address guard. Lightpanda receives a temporary loopback replay,
with no credentials or inherited environment; its proxy is restricted to that
replay. Cross-origin requests, writes, resource redirects and navigation to
other documents are refused. The replay records binary/version, source and
rendered hashes, resource counts and byte totals. The origin changes; sites
requiring live origin state, cross-origin resources or login may not work.

### Compare extraction engines

Compare static and dynamic extraction from one guarded response:

    MASTER/bin/master browse https://example.org/ --engine compare --select main

The static observation remains available if replay fails. Timings separate
initial fetch and extraction; dynamic timing includes binary admission,
process startup, resource retrieval and DOM extraction. Each admitted replay
resource carries its URL, byte count and SHA-256. Comparisons do not certify
content accuracy. Results are INCONCLUSIVE for live-site behaviour. Do not run untrusted scripts
on a machine with private files, credentials or accessible internal services.

### Prepare native browsers

Prepare both pinned native releases with one command:

```zsh
MASTER/bin/master browsers prepare
MASTER/bin/master browsers verify
```

`browsers plan` reports exact asset sizes and SHA-256 values without downloading.
Preparation verifies the pinned release bytes before extraction, installs privately
under `$XDG_DATA_HOME/master/browsers` (default `~/.local/share/master/browsers`),
and reuses intact installations. An invalid existing install requires explicit
inspection and removal. Both adapters discover managed binaries automatically.
Explicit absolute binary overrides remain operator-trusted, not pin-verified.
`MASTER_AUTO_INSTALL_BROWSERS=1` permits on-demand preparation for explicitly
requested Lightpanda browsing, not automatic downloads during /fix. No Docker,
root installation or installation on vm23. Isolation remains the operator's
responsibility; native macOS builds are pinned but have not been executed here.

Pinned compatibility smoke test (Lightpanda 1.0.7, Obscura 0.2.8):

```zsh
export MASTER_BROWSER_ISOLATED=1
export MASTER_LIGHTPANDA_BIN=/absolute/path/lightpanda
export MASTER_OBSCURA_BIN=/absolute/path/obscura
MASTER_BROWSER_ENGINE_SMOKE=1 ruby MASTER/test/test_browser.rb
MASTER_BROWSER_ENGINE_SMOKE=1 ruby MASTER/test/test_perception.rb
```

Use an egress-denied disposable sandbox for these fixtures. No remote sites,
credentials or model calls are needed. The fixture verifies actual JavaScript
execution and native face PNG capture; it does not prove aesthetic acceptance.

### A sandbox that resets between turns

This host loses `/tmp`, `$HOME` and apt packages between turns. Keep the toolchain in `/workspace/toolchain`, which survives. Measured on Debian 13, 2026-12-21:

```console
$ sudo apt-get install -y libssl-dev zlib1g-dev libyaml-dev build-essential zsh ksh libvips42
$ curl -fsSL -o ruby-3.4.1.tar.gz https://cache.ruby-lang.org/pub/ruby/3.4/ruby-3.4.1.tar.gz
$ sha256sum ruby-3.4.1.tar.gz   # 3d385e5d22d368b064c817a13ed8e3cc3f71a7705d7ed1bae78013c33aa7c87f
$ tar xzf ruby-3.4.1.tar.gz && cd ruby-3.4.1
$ ./configure --prefix=/workspace/toolchain/ruby --disable-install-doc --without-gmp
$ make -j4 && make install
$ /workspace/toolchain/ruby/bin/gem install --no-document nokogiri webrick ferrum sass-embedded ruby-vips
```

Put `/workspace/toolchain/ruby/bin` first on `PATH`. `rake verify` then reports 1484 runs, 16660 assertions, 0 failures, 0 skips.
