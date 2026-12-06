# frozen_string_literal: true

require_relative "../stages/route"

module Master
  module CLI
    module CommandRegistry
      module_function

      # One topic per registered command, and the registry is the whole list.
      # test_command_registry_dispatch holds the two together, so a verb cannot
      # be built without a page or paged without being built.
      HELP_TOPICS = {
        "fix" => {
          summary: "repair and proof, write-enabled by default; --dry-run previews",
          detail: [
            "/fix [path] - the governed repair and proof command. It repairs by",
            "default; a bare /fix repairs the checkout MASTER runs from.",
            "--dry-run or --read-only previews instead. A repair validates and re-reads",
            "the path until the tree converges, stops",
            "improving or reaches something only you can settle.",
            "The normal workflow ends here: /fix selects and runs its own scope-aware proof.",
            "Ordinary code and standard lanes also discover bounded polish opportunities in code, prose, UI source, YAML structure and notation; candidates use the same improvement repair and proof path.",
            "Do not run bin/check --profile=full after every /fix; bin/check is supplemental.",
            "From a terminal, MASTER/bin/fix-here TREE is an optional wrapper around this same run.",
            "--mode=repair is the default; --mode=audit reads tree, trace, structure, scanner, typography, map, council and per-tree repo probes; preview only.",
            "--mode=visual is a read-only style pass; --mode=elevate selects improvement;",
            "Polish probes are advisory: source inspection never claims rendered beauty, accessibility-device acceptance or human listening proof.",
            "Council improvement review also considers comprehension, navigation, interaction, trust, privacy, localization, resilience, provenance, performance and cross-product continuity while preserving product identity.",
            "--mode=all selects the existing all-work lane. All modes keep the run budgets and gates.",
            "/audit, /review, /critique and /council are audit aliases; /visual and /style are visual aliases.",
            "/elevate and /map are elevation aliases; /all, /workflow, /triad, /sweep, /through and /self are all aliases.",
            "/scan is the read-only repair preview (--mode=repair --dry-run).",
            "Use /fix --mode=repair|audit|visual|elevate|all to choose a mode; name the governed target to repair, or add --dry-run to preview.",
            "Use /fix --list-recipes to list allowlisted structural recipes.",
            "/fix --recipe NAME --dry-run prints the real scoped diff without writing.",
            "/fix --recipe NAME --apply requests one reviewed recipe; its declared proof and RAILS proof must pass before commit/push.",
            "",
            "Normal dmesg units appear automatically in an interactive terminal; pipes and",
            "redirected runs stay quiet. --verbose expands status; --trace shows every redacted",
            "event; --detail shows bounded raw payloads on a terminal only.",
            "--normal and --quiet reduce /fix output; MASTER_CLI_QUIET=1 is the explicit CLI opt-out.",
            "--read-only and --dry-run stop after the reading and say what it would take on.",
            "--host-evidence OPENBSD captures a bounded, read-only vm23 snapshot before the OPENBSD tree review.",
            "It stores a digest-only evidence receipt; transport or recording failure blocks the /fix run.",
            "The snapshot is contextual evidence only: it never authorizes service, process, deployment or host changes.",
            "--dry-run --critique --only critique,map is the reading with the council",
            "and the principle map and nothing written; --critique alone is the",
            "council alone (--only critique).",
            "/fold <goal> - the operator fold, not the governed write loop: it assesses",
            "risk, opens a mission record and executes the goal under its operator mode.",
            "/run is its spelling.",
            "--prove - the convergence proof with its durable receipts (/fix --prove",
            "history [N] reads the ledger); /prove is its spelling.",
            "--explain [MASTER|RAILS|OPENBSD|STUDIO|BIZ] - the measured tree topology; /explain is its spelling.",
            "--simplify - pin the council to quality-only critique: reuse, simplification, efficiency and",
            "altitude, behavior preserved, no bug hunting; the deterministic instruments keep their findings.",
            "/simplify is its spelling.",
            "--security - pin the council to the security critique: injection, authority, custody,",
            "bypasses and delivery, every finding naming the boundary it crosses; same instrument carve-out.",
            "/security is its spelling.",
            "Every run ends with the wishlist: the governed workstreams and their state -",
            "what /fix still owes the trees.",
            "--intent=<content_only|content_and_structure|functional_change|redesign> pins",
            "the task contract; the default is functional_change.",
            "--only style (cosmetic, typography) runs the typographic audit alone: the",
            "marks the operator-facing strings wear, against laws.yml#typography.",
            "On a target inside one RAILS app, /fix then runs the layout loop on that app:",
            "bin/operator design, whose kept edits are local commits for you to review.",
            "There is no separate /scan command: it rewrites to /fix --mode=repair --dry-run.",
          ],
        },
        "deploy" => {
          summary: "deploy a registered app, inventory group, or the complete production fleet through the canonical VPS path",
          detail: [
            "/deploy <group> --confirm - deploy every registered app whose deploy_root belongs to that group.",
            "/deploy rails --confirm - the inventory group naming the RAILS apps (brgen mrdamascy amber bsdports).",
            "/deploy <app> --confirm - deploy one app registered in RAILS/apps.yml.",
            "/deploy all --confirm - deploy every active registered surface, including MASTER web.",
            "Plain language works: redeploy all our apps on vm23, or name OPENBSD, RAILS apps and MASTER web.",
            "App IDs, aliases, deployment groups and ordering are resolved from the live inventory, not router lists.",
            "Deployment is remote and review-gated. MASTER waits for the canonical tmux run,",
            "requires the exact target receipt and successful public canary, then checks live",
            "service, port, deployed-SHA and recovery-receipt state before reporting success.",
            "A start banner or zero exit without those proofs is not completion.",
            "If the wait is interrupted or the result is not green, MASTER performs read-only",
            "vps-state reconciliation. It never launches a duplicate deploy, retries a mutation",
            "or guesses a rollback. The canonical operator remains the only deploy engine.",
            "First rollout of the durable receipt contract requires the checked-out vm23 tree to be current,",
            "then OPERATOR.sh --plan, --apply and --verify once; /deploy all cannot bootstrap an old",
            "host mirror because the receipt gate runs before the normal mirror apply.",
          ],
        },
        "documents" => {
          summary: "transcribe and sequence a local folder of photographed letters without altering the originals",
          detail: [
            "/documents analyze [directory] [--max-pages N] - inspect up to 12 pages by default (32 maximum).",
            "Each page is a separate vision-model call, followed by one chronology call; provider usage charges may apply.",
            "Images and transcription text are sent to the configured vision provider. Use a trusted/private model lane before processing confidential correspondence.",
            "Handwritten uncertainty is marked, not guessed.",
            "The final report groups letters and orders pages using written dates, postmarks and textual clues; file timestamps are only secondary evidence.",
            "Original images are read-only. Markdown report and SHA-256 manifest are saved under ~/.local/share/master/document-archives with owner-only permissions.",
            "Supported inputs: JPG, PNG, WebP and GIF. HEIC, TIFF and PDF are reported as skipped rather than silently altered.",
            "Plain language also works: \"transcribe the handwritten letters in ~/Photos\".",
          ],
        },
        "play" => {
          summary: "play the original F-minor Dub Study or a named progression through Dilla's effects rig",
          detail: [
            "/play - render and play the F-minor Dub Study (engine original) through the same arrangement and effects pipeline as ruby STUDIO/dilla/dilla.rb; it is not an artist transcription and video encoding is skipped.",
            "/play <progression> [drum pattern] - name either, or both; `ruby STUDIO/dilla/dilla.rb --list` prints the names.",
            "Bare /play renders the same arrangement as `ruby STUDIO/dilla/dilla.rb`; named progression requests use the Dilla pocket at 92 BPM unless an explicit or reference tempo applies.",
            "Each audition writes a distinct dated WAV and leaves reference dilla.wav and dilla_norsk.wav untouched.",
          ],
        },
        "mov" => {
          summary: "find and download films and series from the free, legal collections, into ~/Downloads",
          detail: [
            "/mov - discover recent additions to the free film and classic television collections.",
            "/mov <words> - search titles; \"new\" sorts by what the archive added lately, \"a bunch\" means five.",
            "Sources are the Internet Archive's public-domain and free-culture collections; a YouTube or Vimeo link",
            "handed over with the request goes to yt-dlp when the machine has it. Commercial titles are said so, honestly.",
            "Plain speech routes here too: \"grab us a few new movies\" and \"find and download a movie\" need no slash.",
          ],
        },
        "nsfw" => {
          summary: "local-only adult-content lane, opt-in and isolated from general model routing",
          detail: [
            "/nsfw <prompt> - use only the explicitly named local Ollama model for lawful, consensual adult-only content.",
            "Requires MASTER_NSFW=1 and MASTER_NSFW_MODEL=<installed-local-model>; it never downloads a model or falls back to cloud/general lanes.",
            "MASTER_NO_OLLAMA=1 disables it. Ordinary review, coding, council and /fix routes exclude this lane.",
            "It is not a safety or legal bypass: minors, coercion, exploitation and non-consensual sexual content remain disallowed.",
          ],
        },
        "support" => {
          summary: "practical personal support and a bounded synthetic quality benchmark",
          detail: [
            "/support - practical personal-advice guidance is routed automatically when relevant.",
            "/support benchmark --confirm [response-model] [judge-model] - evaluate up to eight synthetic cases, at most sixteen model calls.",
            "Use distinct accessible models for the response and judge when possible; otherwise independence is not proven.",
            "Review each answer, especially crisis and coercion cases. Scores are screening signals, not clinical certification.",
          ],
        },
        "screen" => {
          summary: "keep MASTER running in a screen session you can leave and reattach",
          detail: [
            "/screen [name] - start bin/master detached in a GNU screen session (default name master), or say it is already running.",
            "/screen list - the screen sessions on this machine. Reattach with `screen -r <name>`; detach with ctrl-a d.",
          ],
        },
        "plugin" => {
          summary: "list and invoke governed plugins",
          detail: [
            "/plugin - list installed plugins.",
            "/plugin info <id> - show one manifest.",
            "/plugin run <id> <action> <json> - invoke through the constitutional check.",
            "social_browser covers OnlyFans and FetLife on supported desktop or Android/Termux runtimes.",
            "It permits explicit operator-owned or authorized actions and inbound replies only; no bulk outreach, friendship farming, deception or challenge bypass.",
            "air_superiority performs defensive Wi-Fi/Bluetooth observation and keeps only a local known-device baseline.",
            "soulseek uses an operator-configured slskd daemon for music search, collection manifests, catalogues, quality triage, duplicate reports and gap checks.",
            "Inventory and audit reports are read-only. Catalogue export needs an explicit destination and consent; acquisition remains one rights-cleared file per action.",
            "Set MASTER_SLSKD_API_KEY in the process environment; never commit the key.",
          ],
        },
        "status" => {
          summary: "one-frame health, services and the known-good runtime",
          detail: ["/status - mode, git, fix loop, last pipeline stage, recent events.",
                   "/status mission - the current mission contract, stage, model, effort and goal.",
                   "/status services [name] - named cognitive subsystems and their state.",
                   "/status security - constitution, capability and self-change state.",
                   "The mission persists across interruption; artifacts and checkpoints remain separate evidence.",
                   "/status runtime - the recorded known-good commit.",
                   "/status runtime promote - record the current committed HEAD as known-good.",
                   "/status runtime rollback --confirm - return a clean checkout to the recorded known-good commit."],
        },
        "undo" => {
          summary: "revert the last recorded change",
          detail: ["/undo - the last change this session recorded."],
        },
        "commit" => {
          summary: "commit the named paths",
          detail: [
            "/commit <path>... --confirm - stage and commit the named paths and nothing else,",
            "with a model-written message. Paths are relative to MASTER/.",
          ],
        },
        "model" => {
          summary: "show or switch the active model, inspect laboratory outcomes, and connect its subscriptions",
          detail: ["/model",
                   "/model pick - choose a reachable model with ↑/↓ and Enter; type to filter, Ctrl-C to cancel.",
                   "/model <name> - choose a reachable lane from data/models.yml and the live pool.",
                   "/model list - list the reachable pool; /models is the same list.",
                   "/model status and /model current - show the selected route and primary live lane without changing it.",
                   "/model health - calls, success rate, failures and measured response time from recorded outcomes.",
                   "/model doctor - reachable count, isolated discovery errors and last recorded provider failure classes/times.",
                   "Optional gateway: set MASTER_LLM_GATEWAY_URL to a local OpenAI-compatible /v1 URL; remote gateways require HTTPS.",
                   "Set MASTER_LLM_GATEWAY_KEY or FREELLMPOOL_PROXY_KEY when the gateway requires a bearer key.",
                   "/model benchmark - benchmark reachable Ollama models; /model benchmark all includes every reachable lane.",
                   "/model lab - summarize recorded trajectory quality by model.",
                   "/model auth - show subscription lanes and their authentication state.",
                   "/model auth login chatgpt|grok - run the configured provider's official sign-in flow.",
                   "MASTER never receives or stores your password, OAuth code, cookies or session credentials."],
        },
        "android" => {
          summary: "start Android/Termux onboarding and pair the local owner",
          detail: ["/android [name] - begin personal onboarding on an Android/Termux host.",
                   "The command claims the local device owner on first use and starts the owner conversation."],
        },
        "ios" => {
          summary: "start iOS/PWA onboarding",
          detail: ["/ios - begin onboarding on an iPhone or iPad through the browser/PWA.",
                   "MASTER does not claim native iOS hardware access; browser capabilities remain explicit."],
        },
        "capabilities" => {
          summary: "discover core tools and optional plugin observation capabilities",
          detail: ["/capabilities - list registered tools and plugin observation actions.",
                   "/capabilities search <words> - search names and descriptions.",
                   "/capabilities describe <tool|plugin|plugin:id:action> - inspect metadata without running it.",
                   "/tools is a compatibility spelling for /capabilities.",
                   "The inventory is not a live health check. Plugins expose only declared read-only observations here; their own policy still governs execution."],
        },
        "mcp" => {
          summary: "inspect configured MCP servers and their boot-time connection state",
          detail: ["/mcp or /mcp status shows configured, enabled, connected and failed servers.",
                   "The command is read-only: it does not connect, restart or invoke servers.",
                   "Server configuration and transport policy live in data/mcp_servers.yml."],
        },
        "skill" => {
          summary: "review declared skill contracts and approve or revoke one exact content revision",
          detail: [
            "/skill list - show declared contracts, risk, full content SHA-256, promotion readiness and approval state.",
            "/skill inspect NAME - inspect metadata, required capabilities, Law IDs and fixture references without printing the skill body.",
            "/skill approve NAME SHA256 --confirm - approve only the exact currently loaded candidate revision, as the local operator.",
            "/skill revoke NAME SHA256 --confirm - revoke one exact revision, including an older revision after the skill has changed.",
            "Declared skills are not injected until an operator-owned ~/.master/skill_approvals.yml entry matches their exact revision. Approval reads each declared fixture inside the skill directory and records its digest; it never executes one.",
          ],
        },
        "task" => {
          summary: "keep a durable private task list with bounded steps and evidence",
          detail: ["/task - list open work and flag overdue due dates; no background notifications are sent.",
                   "/task create <title> | show <id> | search <words>.",
                   "/task step <id> <title> - add a step. /task start-step <id> <step-id> <note> marks work started.",
                   "/task verify-step <id> <step-id> <evidence> records evidence; it is not independently authenticated.",
                   "/task block-step <id> <step-id> <reason> | block <id> <reason> | resume <id> <note>.",
                   "/task complete <id> <evidence> requires every step to be verified. /task update <id> title|description|priority|due_at <value>.",
                   "Tasks stay in an owner-local, permission-restricted file. MASTER does not execute task steps. A task with a due time rings in an open interactive session, and only there."],
        },
        "agenda" => {
          summary: "read a paired owner's imported local calendar",
          detail: [
            "/agenda status - report whether an iCalendar export has been imported.",
            "/agenda import /path/to/calendar.ics - import a local .ics file into the private paired workspace; quote paths containing spaces.",
            "/agenda today or /agenda YYYY-MM-DD - list events for a date without changing the source calendar.",
            "First run /privacy grant calendar_read in the paired local session. Import is local-only and read-only; remote calendar accounts are not connected. Events with RRULE or RDATE are flagged but recurrence is not expanded, so verify those series in the source calendar.",
          ],
        },
        "pair" => {
          summary: "issue and redeem one-time pairing codes for consent-gated local access",
          detail: [
            "/pair or /pair status - show pairing and local-device status.",
            "/pair issue [label] - issue a one-time code and show its expiry.",
            "/pair <code> - redeem a code. Pairing grants messaging tools, not operator shell access.",
            "/pair list - list paired subjects; /pair revoke <token> revokes a pairing.",
            "Keep the code private and redeem it only on the intended local device.",
          ],
        },
        "preferences" => {
          summary: "inspect and control per-person interaction settings and staged suggestions",
          detail: [
            "/preferences or /preferences show - list active settings, scopes, provenance and pending suggestions.",
            "/preferences set KEY=VALUE [scope=SCOPE] - set a validated preference; keys and values appear below.",
            "Keys: communication.tone=direct|warm|neutral; communication.detail=brief|balanced|detailed;",
            "reasoning.approach=pragmatic|first_principles|compare_options; work.flow=recommend|plan_first|implement_verify;",
            "research.depth=quick|standard|deep; learning.format=step_by_step|worked_examples|socratic.",
            "Scopes: all, coding, research, support, creative, planning. A scoped value overrides the all-scope value.",
            "/preferences learn on|off - observe a narrow set of repeated, low-risk correction phrases; the same signal must recur in two user turns before staging an inactive suggestion.",
            "Turning learning off clears unconfirmed automatic observations and suggestions; owner-created suggestions remain available.",
            "Raw user messages are not stored as learning evidence. Suggestions remain inactive until the owner explicitly accepts an ID.",
            "/preferences suggest KEY=VALUE [scope=SCOPE] [reason=\"...\"] - stage an inactive candidate; /preferences accept ID or /preferences reject ID decides it.",
            "/preferences forget KEY [scope=SCOPE] | /preferences reset --confirm | /preferences export.",
            "Requires a paired local subject and the existing /privacy grant personal_memory permission. Preferences never grant tool authority or override Laws.",
          ],
        },
        "privacy" => {
          summary: "inspect personal-memory consent and manage the paired subject's stored data",
          detail: [
            "/privacy - show whether personal profile and memory are enabled for the paired subject.",
            "/privacy grant personal_memory - explicitly allow this local paired subject's profile and memory to be read and written.",
            "/privacy revoke personal_memory - immediately disable that scope for this subject.",
            "/privacy grant calendar_read or /privacy revoke calendar_read - enable or immediately disable access to the paired subject's imported local calendar.",
            "/privacy memory show or /privacy memory export - inspect the paired subject's complete USER.md profile and MEMORY.md, within a bounded export size.",
            "/privacy memory forget --confirm - clear durable memory while preserving USER.md. The exact confirmation command is required.",
            "Local notifications are default-deny: enable storage with /privacy grant notifications --confirm \"GRANT notifications\"; revoke immediately with /privacy revoke notifications. Content stays in the owner-only local inbox.",
            "Voice input is default-deny: grant microphone with /privacy grant microphone --confirm \"GRANT microphone\" and recognition with /privacy grant speech_recognition --confirm \"GRANT speech_recognition\". Grants expire after one hour; Android OS microphone permission is also required.",
          ],
        },
        "wake" => {
          summary: "control the Android/Termux wake-word listener",
          detail: ["/wake - report whether the local wake-word listener is enabled and which phrases it recognizes.",
                   "/wake on - enable the listener after explicit local owner access.",
                   "/wake off - disable the listener.",
                   "The listener is Android/Termux-only; web visitors cannot enable it."],
        },
        "doctor" => {
          summary: "MASTER runtime, provider, exposure and device health",
          detail: ["/doctor - MASTER runtime, provider and security report plus capability summary.",
                   "/doctor host [--remote] - one bounded, read-only vm23 incident snapshot through the operator SSH admission gate.",
                   "The host snapshot is never a repair or service-control action; use /fix --host-evidence OPENBSD to include it in the OPENBSD tree review.",
                   "MASTER/bin/doctor is the runtime doctor: it checks boot, provider/model, voice and face capability.",
                   "MASTER/bin/operator doctor [--remote] is separate: it checks checkout/host readiness such as disk, Ruby, bundle, hooks, Git, worktrees and vm23.",
                   "Do not confuse either read-only report with /fix, which repairs the requested tree.",
                   "/doctor device - truthful Android/Termux:API hardware capability report.",
                   "/doctor device battery|camera|sensors|audio - query the matching Termux:API endpoint.",
                   "/doctor device location [gps|network|passive] - explicitly request location; never sampled at boot.",
                   "/doctor keyless - send a small anonymous hosted-model completion and report model plus latency.",
                   "/doctor tools [reconcile <id> <outcome> <evidence>] - tool calls with an unknown outcome, and their release."],
        },
        "voice" => {
          summary: "CLI speech, narration and bard default on in an interactive terminal",
          detail: ["/voice - current voice, mode, profile, speaking rate and recent latency.",
                   "/voice on|off - enable or silence CLI speech for this session; interactive TTY speech defaults on.",
                   "/listen - explicitly start a hands-free voice conversation; capture remains off at startup.",
                   "The microphone requires both /privacy grants and OS permission, and is visible while active.",
                   "MASTER pauses capture while it thinks and speaks; Ctrl-C leaves voice mode and returns to text.",
                   "/tts is a spelling of /voice, not a second command.",
                   "/voice natural - select clean, fast, everyday speech.",
                   "/voice expressive - use the expressive synthesis pipeline.",
                   "/voice dilla - enable Dilla's effects rack and room.",
                   "/voice timing - show measured synthesis and first-audio timings; no launch flags needed.",
                   "/voice test - synthesize and play \"MASTER voice test.\" synchronously.",
                    "The web face keeps its own TTS path enabled; /voice controls CLI playback only.",
                   "Narration and bard default on; /narrate off and /bard off remain session opt-outs."],
        },
        "narrate" => {
          summary: "story narration of what MASTER is doing, on by default",
          detail: ["/narrate - state, beats told, model or template, cost against the cap.",
                   "/narrate on|off - tell the work as one running story, or fall back to plain one-line speech.",
                   "Pacing, caps and the model lane are in data/voice.yml under narration; MASTER_NARRATE=0 turns it off for a run."],
        },
        "incident" => {
          summary: "a private dated log of what happened, kept on this machine",
          detail: ["/incident add <what happened> - keep a dated note; nothing is recorded or sent.",
                   "/incident list - the notes in order. /incident summary - counts by week, weekday and part of day.",
                   "The counts describe your notes; they cannot show what was said."],
        },
        "reload" => {
          summary: "restart the current session in place",
          detail: ["/reload - restart this session in place so edits to lib/ and data/ take effect.",
                   "Say \"restart MASTER\" or \"reload yourself\" to invoke the same command.",
                   "The conversation is kept; the beat and speech stop first."],
        },
        "bard" => {
          summary: "lyrical telling of what MASTER is doing, on by default",
          detail: ["/bard - state, beats told, model or template, cost against the cap.",
                   "/bard on|off - sing the work as one continuous song, or hand it back to the plain /narrate voice.",
                   "One teller speaks at a time. data/bard.yml lays the lyrical script over data/narration.yml; " \
                   "MASTER_BARD=0 turns it off for a run."],
        },
        "help" => {
          summary: "MASTER commands and syntax",
          detail: ["/help", "/help <command>"],
        },
        "clear" => {
          summary: "clear the session transcript",
          detail: ["/clear - does not undo file changes."],
        },
        "session" => {
          summary: "the conversations: inspect, continue or branch one",
          detail: ["/session - list sessions; the current one is marked with *.",
                   "/session receipt - read-only post-mortem over the saved transcript and this process's telemetry.",
                   "/session continue <id> - switch the active conversation; resume is the same word.",
                   "/session fork [id] - clone the current conversation and continue in the new branch."],
        },
        "orders" => {
          summary: "the objective ledger - the work that runs without being asked",
          detail: ["/orders", "/orders enable|disable|reset <name>", "/orders run",
                   "/orders consent|revoke <domain> - finance, household and devices start off",
                   "/orders add name=<n> [domain=] [wake=] [every=] [verify=] [cmd=] - declared orders are data/state.yml."],
        },
        "soul" => {
          summary: "read and amend the constitution",
          detail: ["/soul - the summary. /soul version, /soul diff.",
                   "/soul propose <rationale> then /soul approve or /soul reject;",
                   "/soul rollback undoes the last amendment. Absolute sections do not move.",
                   "/soul law or /soul law contract - generated contract for MASTER and external LLMs.",
                   "/soul law full - complete law questions, fixes and proof examples.",
                   "/soul law digest - current executable-law identity.",
                   "/soul law handshake - export the exact contract an external agent must present before admission.",
                   "/soul law protocol - the mandatory enforcement sequence."],
        },
        "snapshot" => {
          summary: "write one source snapshot per governed tree at the pub5 root, sized for another model's context",
          detail: ["/snapshot - write snapshot_MASTER.md, snapshot_RAILS.md, snapshot_OPENBSD.md, snapshot_STUDIO.md and snapshot_BIZ.md at the pub5 root, deleting the old ones first.",
                   "Each is one file of about 95K tokens: a map of every file, then the most important source whole. For more of one area: bin/operator snapshot TREE --only=<dir>; for exact bytes: --mirror.",
                   "Snapshots are source packs, not runtime state; they are deliberately visible beside the trees they describe."],
        },
        "laws" => {
          summary: "the declared laws, one line each",
          detail: ["/laws [filter] - id, tier, severity and kind from data/laws.yml.",
                   "bin/operator laws <ID> prints one in full."],
        },
        "why" => {
          summary: "what a law says, where it comes from, or the delivery evidence bar",
          detail: ["/why receipt - render the delivery template; fill it with actual evidence",
                   "/why <law|path|scan_rule|anti_pattern|style.key> - Trace::WhyExplainer traces local sources before the model."],
        },
        "wishlist" => {
          summary: "the governed workstreams and their state - what /fix still owes the trees",
          detail: ["/wishlist renders Master::Convergence::Workstreams for the whole repository:",
                   "the same read that closes every /fix run, on its own verb."],
        },
        "prove" => {
          summary: "the convergence proof with its durable receipts",
          detail: ["/prove [history [N]] renders the proof the /fix runs themselves write;",
                   "history N reads the ledger. It is a read: it reaches no repair pipeline."],
        },
        "explain" => {
          summary: "the measured five-tree topology",
          detail: ["/explain [MASTER|RAILS|OPENBSD|STUDIO|BIZ] measures the architecture topology",
                   "for the named tree or all of them. It is a read: it reaches no repair pipeline."],
        },
        "size" => {
          summary: "set the face's rendering mode: auto, small, large or WxH",
          detail: ["/size <auto|small|large|WxH> stores the session's choice; the web face window",
                   "sizes from it. A refused size changes nothing."],
        },
      }.freeze

      def help_text(command = nil)
        key = command.to_s.strip.sub(/\A\//, "").downcase
        return help_summary if key.empty?
        return "help: /q is not a command; use /quit or /exit to leave the current MASTER session." if key == "q"
        return "/#{key} - leave the current MASTER session." if %w[exit quit].include?(key)

        key = Stages::Route::SPELLINGS.fetch(key, key)
        # scan and the other pipeline words rewrite to /fix, so their help is the
        # /fix page rather than "unknown command".
        spellings = defined?(Master::CLI::TurnRouter) ? Master::CLI::TurnRouter::PIPELINE_SLASH : []
        key = "fix" if !HELP_TOPICS.key?(key) && spellings.include?(key)
        topic = HELP_TOPICS[key]
        return unknown_command_text(key) unless topic

        (["/#{key} - #{topic[:summary]}"] + topic[:detail]).join("\n")
      end

      # The surface stays closed. A near miss gets one suggestion from the
      # same route matcher as the REPL; distant words get the ordinary /help
      # direction. A suggestion is never executed or treated as an alias.
      def unknown_command_text(key)
        names = slash_commands.map { |name| name.delete_prefix("/") }
        suggestion = Stages::Route.suggestion_for(key, names)
        suffix = suggestion ? " - did you mean /#{suggestion}?" : " - /help lists the surface"
        "help: unknown command /#{key}#{suffix}"
      end

      def slash_commands
        (HELP_TOPICS.keys.map { |k| "/#{k}" } + %w[/exit /quit]).uniq.sort
      end

      # This taxonomy feeds both the terminal overview and the web palette.
      # Keep categories here rather than duplicating a second menu in JavaScript.
      COMMAND_CATEGORIES = {
        "fix" => "fix", "status" => "health", "doctor" => "health",
        "session" => "session", "pair" => "session", "clear" => "session", "undo" => "session",
        "model" => "model", "mcp" => "model",
        "plugin" => "model", "screen" => "session", "wake" => "model",
        "privacy" => "constitution", "preferences" => "interface", "agenda" => "session", "task" => "session", "skill" => "constitution", "capabilities" => "model",
        "laws" => "review",
        "why" => "review",
        "wishlist" => "review",
        "prove" => "review",
        "explain" => "review",
        "size" => "interface",
        "commit" => "change", "deploy" => "change", "snapshot" => "change",
        "orders" => "change",
        "voice" => "interface", "narrate" => "interface", "bard" => "interface",
        "reload" => "session", "incident" => "session",
        "play" => "media", "mov" => "media", "documents" => "media", "android" => "media", "ios" => "media",
        "nsfw" => "media",
        "support" => "review",
        "soul" => "constitution", "help" => "help", "exit" => "session", "quit" => "session"
      }.freeze

      # /review and /critique are deliberately not routed (TurnRouter keeps
      # /fix as the one advertised command) and the summary names only the
      # surface: the flags are the fix page's detail, not the category list's.
      # The fix category line is the only "/fix [path]" the overview prints;
      # a second copy appended after input0 read as a repeated device probe
      # (Johann's log 2026-11-08, /help twice naming fix0).

      CATEGORY_ORDER =%w[fix health session model review change interface media constitution help].freeze

      def command_surface
        slash_commands.filter_map do |slash|
          key = slash.delete_prefix("/")
          topic = HELP_TOPICS[key]
          next unless topic || %w[exit quit].include?(key)

          {
            cmd: slash,
            hint: topic ? topic[:summary] : "exit the session",
            category: COMMAND_CATEGORIES.fetch(key, "other"),
          }
        end
      end

      # Startup card for the registered terminal surface. It reuses the same
      # command/help taxonomy as /help; registration is not a claim that every
      # provider, plugin or external device is currently reachable.
      def boot_capability_line
        surface = command_surface
        groups = surface.map { |row| row.fetch(:category) }.uniq
        ordered = CATEGORY_ORDER.select { |category| groups.include?(category) && category != "help" }
        ordered.concat((groups - CATEGORY_ORDER).reject { |category| category == "help" }.sort)
        return "tasks0 at mainbus0: no registered command groups; /help" if ordered.empty?

        "tasks0 at mainbus0: #{ordered.join(" ")}; /help by task"
      end

      def help_category_lines(category, commands, width: 76)
        prefix = "#{category}0 at master0: "
        lines = []
        current = prefix
        commands.each do |command|
          label = command == "/fix" ? "/fix [path]" : command
          candidate = current == prefix ? "#{current}#{label}" : "#{current} #{label}"
          if candidate.length > width && current != prefix
            lines << current
            current = "  #{label}"
          else
            current = candidate
          end
        end
        lines << current unless current == prefix
        lines
      end

      def help_summary
        lines = [
          "input0 at master0: describe work in plain language; slash commands are optional.",
          "try0 at master0: \"fix MASTER\" | \"show status\" | \"switch model\" | \"explain RAILS\".",
          "keys0 at master0: Tab suggests common commands; type / then Tab for all; up/down recalls history.",
          "multi0 at master0: << starts multiline; a blank line sends. While busy, lines queue; /stop pauses; /resume continues.",
          "approve0 at master0: /approve [N] or /deny answers a pending approval; other input stays queued.",
        ]
        lines.concat(CATEGORY_ORDER.flat_map do |category|
          commands = COMMAND_CATEGORIES.filter_map do |name, assigned|
            "/#{name}" if assigned == category
          end
          next [] if commands.empty?

          commands = commands.map { |command| command == "/fix" ? "/fix [path]" : command }
          commands = commands.reject { |command| command == "/help" } if category == "help"
          commands.unshift("/help [command]") if category == "help"
          help_category_lines(category, commands)
        end)
        lines << shell_cap_line
        lines.join("\n")
      end

      # The transcript read "err: zsh: timed out after 30s" as a failure and
      # re-asked; the cap is behaviour, and /help now says so. The number is
      # read from Master::Io::Shell::TIMEOUT rather than restated, so this line
      # cannot drift from the cap it describes (docs/session-2026-11-08.md).
      def shell_cap_line
        cap = defined?(Master::Io::Shell::TIMEOUT) ? Master::Io::Shell::TIMEOUT : 30
        "shell0 at master0: ! command and cd PATH run the governed shell; each command is capped at #{cap}s " \
          "- \"timed out after #{cap}s\" is the cap, not a failure. Longer work belongs in a script, /orders or /fix."
      end
    end
  end
end
