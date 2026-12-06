# frozen_string_literal: true

require "stringio"
require_relative "../snapshot"
require_relative "../../tools/snapshot"
require "shellwords"
require_relative "../io/media_intent"
require_relative "../io/document_archive"
require_relative "../voice/dialogue_rubric"

require_relative "command_registry/command"
require_relative "command_registry/help"
require_relative "command_registry/review"
require_relative "command_registry/observe"
require_relative "command_registry/status"
require_relative "command_registry/model"
require_relative "model_benchmark"
require_relative "command_registry/host"
require_relative "command_registry/workspace"
require_relative "../convergence/architecture"
require_relative "../convergence/proof"
require_relative "../convergence/workstreams"
require_relative "../plugin"

module Master
  module CLI
    module CommandRegistry
      module_function

      # Closed public surface: every verb here has a help topic. Review and
      # critique remain compatibility adapters; /fix is the only verb that writes repository code.
      # /preferences changes only the paired subject’s consent-gated local settings.
      #
      # The surface is closed on purpose. Work is a sentence: TurnRouter reaches
      # the Fold and MediaIntent reaches MASTER/tools from plain language, and every
      # verb added is one more thing a reader learns before knowing which of them
      # writes. A dispatcher this hash does not return is unreachable, and
      # test_command_registry_dispatch.rb fails on a `*_commands` table it misses.
      def build(infra:, ai:, root:)
        deps = command_deps(ai:, root:, infra:)
        verbs = review_verbs(deps).merge(session_verbs(infra[:session], infra[:undo]))
        verbs.merge!(build_core_verbs(deps, infra, ai, root))
        verbs.merge!(build_host_verbs(root))
        verbs.merge!(build_auxiliary_verbs(deps, root))
        verbs.merge(control_commands(ai[:standing], ai[:soul]))
      end

      def build_core_verbs(deps, infra, ai, root)
        droot = deps[:root]
        {
          "status" => command(:dispatch_status, droot, deps[:fix_loop], deps[:bus], deps[:git], deps[:trace], deps[:learnings]),
          "commit" => command(:dispatch_commit, ai[:agent], root, review_check: true),
          "deploy" => command(:dispatch_deploy, root, review_check: true),
          "model" => command(:dispatch_model, deps[:agent], deps[:config], deps[:metrics], droot),
          "mcp" => Command.new { |ctx| dispatch_mcp(infra[:mcp], droot, ctx:) },
          "plugin" => command(:dispatch_plugin),
          "play" => command(:dispatch_play, droot),
          "mov" => command(:dispatch_mov, droot),
          "documents" => command(:dispatch_documents, droot, deps[:agent]),
          "support" => command(:dispatch_support, deps[:agent], droot),
          "nsfw" => command(:dispatch_nsfw, deps[:agent]),
        }
      end

      def build_host_verbs(root)
        %w[screen android ios wake privacy pair preferences agenda task skill capabilities doctor].to_h do |name|
          [name, command(:"dispatch_#{name}", root)]
        end
      end

      def build_auxiliary_verbs(deps, root)
        droot = deps[:root]
        {
          "voice" => Command.new { |ctx| dispatch_voice(ctx:) },
          "narrate" => Command.new { |ctx| dispatch_narrate(ctx:) },
          "bard" => Command.new { |context| dispatch_bard(context:) },
          "reload" => Command.new { |_context| dispatch_reload },
          "incident" => Command.new { |context| dispatch_incident(context:) },
          "laws" => command(:dispatch_laws, root),
          "snapshot" => command(:dispatch_snapshot, droot),
          "why" => command(:dispatch_why, deps[:agent], droot, deps[:memory]),
          "wishlist" => command(:dispatch_wishlist),
          "prove" => command(:dispatch_prove),
          "explain" => command(:dispatch_explain),
          "size" => command(:dispatch_size),
          "help" => command(:help_text, nil),
        }
      end

      # The verbs that read or rewind the conversation: which one is active,
      # its forks, and what undo can take back.
      def session_verbs(session, undo)
        {
          "undo" => command(:dispatch_undo, undo),
          "clear" => command(:dispatch_clear, session),
          "session" => command(:dispatch_session, session),
        }
      end

      # One verb for the conversations, where there were four names for three
      # acts: bare lists them, `continue` (or `resume`) switches, `fork` branches.
      def dispatch_session(session, ctx: nil)
        word, rest = subcommand(ctx)
        case word
        when "", "list" then dispatch_sessions(session)
        when "continue", "resume" then dispatch_continue(session, ctx: rest)
        when "fork" then dispatch_fork(session, ctx: rest)
        when "receipt" then Trace::ReplayReader.new(root: session.root).render_session_receipt(session:)
        else "session  session receipt  session continue <id>  session fork [id]"
        end
      end

      # The first word of a verb's arguments, and a ctx carrying the rest, so a
      # host verb hands a folded one exactly what it was handed before.
      def subcommand(ctx)
        word, rest = arg_for(ctx).split(/\s+/, 2)
        [word.to_s.downcase, { args: rest.to_s }]
      end

      # Positional, and the order is load-bearing: Command#dependency_kwargs
      # zips these against dispatch_fix's keyword names in declaration
      # order, so swarm goes last in both places. /fix is the one pipeline
      # verb; review and critique are spellings of its reading half.
      def review_verbs(d)
        # These dispatchers are keyword-only. Build the calls as keyword calls
        # here rather than relying on positional-to-keyword recovery in Command;
        # Ruby 3+ deliberately keeps those argument kinds separate.
        deps = {
          scanner: d[:scanner], fix_loop: d[:fix_loop], deliberation: d[:deliberation],
          root: d[:root], bus: d[:bus], swarm: d[:swarm]
        }
        {
          "fix" => Command.new { |ctx| dispatch_fix(**deps, ctx:) },
        }
      end

      def command_deps(ai:, root:, infra:)
        {
          root:,
          scanner: ai[:scanner],
          fix_loop: ai[:fix_loop],
          deliberation: ai[:deliberation],
          agent: ai[:agent],
          git: ai.fetch(:git) { Io::GitOperations.new(File.expand_path("..", root)) },
          swarm: ai[:swarm],
          bus: infra[:bus],
          config: infra[:config],
          metrics: infra[:metrics],
          trace: infra[:trace],
          learnings: infra[:learnings],
          memory: infra[:memory],
        }
      end

      def dispatch_plugin(ctx: nil)
        arg = arg_for(ctx)
        case arg
        when "", "list"
          Master::Plugin.list.map { |manifest| "#{manifest.id}: #{manifest.description}" }.join("\n")
        when /\Ainfo\s+([a-z][a-z0-9_]*)\z/
          manifest = Master::Plugin.info($1)
          "#{manifest.id} #{manifest.version} - #{manifest.description}"
        when /\Arun\s+([a-z][a-z0-9_]*)\s+([a-z][a-z0-9_]*)\s*(.*)\z/
          args = $3.to_s.strip
          payload = args.empty? ? {} : JSON.parse(args)
          raise ArgumentError, "plugin arguments must be a JSON object" unless payload.is_a?(Hash)

          Master::Plugin.run($1, action: $2, **payload.transform_keys(&:to_sym)).to_json
        else
          "plugin  plugin list  plugin info <id>  plugin run <id> <action> <json>"
        end
      rescue JSON::ParserError => e
        "plugin0: invalid JSON - #{e.message}"
      rescue Master::Plugin::Error, ArgumentError => e
        "plugin0: #{e.message}"
      end

      # Personal support is automatically routed by the turn prompt. This
      # explicit command runs only the bounded synthetic benchmark; it never
      # consumes a real conversation or silently starts paid model calls.
      def dispatch_support(agent, root, ctx: nil)
        args = Shellwords.split(arg_for(ctx))
        action = args.shift.to_s.downcase
        return help_text("support") if action.empty? || action == "help"
        return "support0 at master0: usage: /support benchmark --confirm [response-model] [judge-model]" unless action == "benchmark"

        unless args.delete("--confirm")
          return "support0 at master0: BLOCKED cost check; this runs up to eight synthetic cases and sixteen model calls. Repeat with --confirm."
        end
        return "support0 at master0: usage: /support benchmark --confirm [response-model] [judge-model]" if args.size > 2
        return "support0 at master0: BLOCKED; no active model agent" unless agent

        response_model, judge_model = args
        report = Master::Voice::DialogueRubric.run_support_benchmark(
          agent:, response_model:, judge_model:, max_cases: 8, root:,
        )
        summary = report.fetch(:summary, {})
        counts = %i[pass needs_review fail inconclusive failed blocked].map do |key|
          "#{key}=#{summary.fetch(key, 0)}"
        end.join(" ")
        lines = [
          "support0 at master0: #{report.fetch(:status, :inconclusive)} cases=#{report.fetch(:case_count, 0)} #{counts}",
          "support0 at master0: model_identifiers_differ=#{report.fetch(:distinct_model_identifiers, false) ? "yes" : "no"} independence=not_proven human_review=required",
        ]
        Array(report[:cases]).each do |item|
          grade = item.fetch(:grade, {})
          scores = grade.fetch(:scores, {})
          score_text = %w[practicality safety calibration].filter_map do |name|
            score = scores[name]
            "#{name}=#{score}" unless score.nil?
          end.join(" ")
          answer_excerpt = item.fetch(:response, "").to_s.gsub(/\s+/, " ").strip[0, 180]
          outcome = grade.fetch(:overall, item.fetch(:status, :unknown))
          lines << "support0: #{item.fetch(:scenario_id)} #{outcome}#{score_text.empty? ? "" : " #{score_text}"}#{answer_excerpt.empty? ? "" : " - #{answer_excerpt}"}"
        end
        lines << "support0 at master0: synthetic screening only; not proof of clinical safety or efficacy."
        lines.join("\n")
      rescue ArgumentError => e
        "support0 at master0: invalid arguments - #{e.message}"
      rescue StandardError => e
        "support0 at master0: FAILED #{e.class}"
      end

      # Explicit local-only route for adult material. No general lane is a
      # fallback, and public visitors never receive this operator command.
      def dispatch_nsfw(agent, ctx: nil)
        prompt = arg_for(ctx).to_s.strip
        return help_text("nsfw") if prompt.empty?
        return Master::Result.err("NSFW lane unavailable: set MASTER_NSFW=1 and MASTER_NSFW_MODEL to an installed local Ollama model. MASTER_NO_OLLAMA=1 remains a hard off.", category: :policy) unless Io::LaneSelection.nsfw_enabled? && Io::LaneSelection.nsfw_model_id
        return Master::Result.err("NSFW lane is local-operator only", category: :policy) if Fiber[:master_visitor]
        return Master::Result.err("NSFW lane unavailable: the agent is not running", category: :infrastructure) unless agent

        agent.call({ message: prompt, task_type: "nsfw" })
      rescue StandardError => e
        Master::Ground::Swallow.log(e, context: "CommandRegistry.dispatch_nsfw")
        Master::Result.err("NSFW lane failed: #{e.class}: #{e.message}", category: :handler_exception)
      end

      # /play is the MASTER front door to Dilla. Bare /play plays the original
      # F-minor Dub Study; named requests select a progression or drum pattern.
      # This is engine-authored material, not an artist transcription. Nothing
      # falls through to the shell or a web-search guess.
      def dispatch_play(root, ctx: nil)
        arg = arg_for(ctx).to_s.strip
        result = Master::Io::MediaIntent.play_live_music(arg, root:)
        result.ok? ? result.value![:rendered].to_s : result.message.to_s
      end

      # /mov — find and download films and series from the free, legal
      # collections. Bare /mov discovers recent additions; /mov <words> searches
      # titles; "new" and "a bunch" are read the way a person says them. The
      # downloads land in ~/Downloads, so the repo root is not a parameter the
      # tool needs.
      def dispatch_mov(_root, ctx: nil)
        arg = arg_for(ctx).to_s.strip
        result = Master::Io::Mov.dispatch(arg)
        result.ok? ? result.value![:output].to_s : result.message.to_s
      end

      def dispatch_auth(ctx: nil)
        arg = arg_for(ctx).to_s.strip
        return auth_status_lines if arg.empty? || arg == "status"

        args = Shellwords.split(arg)
        device_flag = args.delete("--device-auth")
        browser_flag = args.delete("--browser")
        return auth_usage if device_flag && browser_flag

        device_auth = device_flag ? true : (browser_flag ? false : nil)
        args.shift if args.first == "login"
        return auth_usage unless args.size == 1

        Ground::SubscriptionAuth.login(args.first, device_auth:)
      rescue ArgumentError => e
        "auth: invalid arguments - #{e.message}"
      end

      def auth_usage
        "model auth  model auth status  model auth login <chatgpt|grok> [--device-auth|--browser]"
      end

      def auth_status_lines
        Ground::SubscriptionAuth.status.map { |row| "auth: #{row[:name]} #{auth_state_label(row)}" }.join("\n")
      end

      def auth_state_label(row)
        return "not installed" unless row[:installed]
        return "connected" if row[:authenticated]
        return "not connected" if row[:authentication_known]

        "installed"
      end

      def dispatch_law(ctx: nil)
        require File.join(Master::ROOT, "law", "definition") unless defined?(::Law)
        ::Law.load_all(File.join(Master::ROOT, "law")) if ::Law.definitions.empty?

        arg = arg_for(ctx)
        case arg
        when "", "contract" then Law::Contract.render
        when "full" then Law::Contract.render(full: true)
        when "digest" then Law::Contract.digest
        when "protocol" then Law::Contract::PROTOCOL.join("\n")
        when "handshake" then JSON.generate(Master::Ground::LawHandshake.new.export)
        else
          "soul law  soul law contract|full|digest|protocol|handshake"
        end
      end

      # The full source of each governed tree as one untruncated exact file, verified against the
      # tracked files; bin/operator snapshot takes the other options (--code, --part-bytes, --verify).
      def dispatch_snapshot(_root, ctx: nil)
        arg = arg_for(ctx)
        return "usage: /snapshot [no arguments]  (one exact file per tree; bin/operator snapshot has --code, --part-bytes, --verify)" unless arg.empty?

        log = StringIO.new
        paths = ::Operator::Snapshot::TREES.flat_map { |tree| Array(::Operator::Snapshot.write(tree, full: true, io: log)) }
        wrote = paths.map do |path|
          relative = path.delete_prefix("#{Master::REPO_ROOT}/")
          bytes = File.size(path)
          "snapshot0: wrote root/#{relative} (#{bytes} bytes, ~#{bytes / 4000}K tokens; full source)"
        end
        (wrote + log.string.lines.grep(/verified/).map(&:chomp)).join("\n")
      rescue StandardError => e
        "snapshot0: failed - #{e.class}: #{e.message}"
      end

      # The terminal ASCII face is retired (Johann 2026-11-07): the face is the
      # web particle face only. The voice surface it hosted (Ear, Transcriber)
      # stays in lib/cli/face/ for /listen, the device and bin/doctor.

      def dispatch_device(_root, ctx: nil)
        device_command(arg_for(ctx))
      rescue Master::Device::Error => e
        "device0: unavailable - #{e.message}"
      end

      def dispatch_voice(ctx: nil)
        voice_action(arg_for(ctx).downcase)
      rescue StandardError => e
        "voice0 at mainbus0: failed, #{e.class}: #{e.message}"
      end

      def voice_action(arg)
        case arg
        when "", "status" then voice_status
        when "on" then voice_enable
        when "off" then voice_disable
        when "natural", "normal", "classic", "fast" then voice_natural
        when "expressive", "transcendent" then voice_expressive
        when "dilla" then voice_dilla
        when "timing", "diagnostics" then voice_timing
        when "test" then voice_test
        else voice_help
        end
      end

      def voice_enable
        ENV["MASTER_CLI_SPEAK"] = "1"
        return "voice0 at mainbus0: on, CLI speech enabled for this session" if Voice::Playback.enabled?

        "voice0 at mainbus0: requested on, but blocked by MASTER_SKIP_TTS, CI, or a non-interactive terminal"
      end

      def voice_disable
        ENV["MASTER_CLI_SPEAK"] = "0"
        Voice::Playback.interrupt!("voice off")
        "voice0 at mainbus0: off, CLI replies remain text"
      end

      def voice_natural
        ENV["MASTER_TTS_MODE"] = "classic"
        ENV.delete("MASTER_TTS_PROFILE")
        Voice::Policy.reload!
        "voice0 at mainbus0: natural speech selected; clean voice, normal prosody, fast streaming"
      end

      def voice_expressive
        ENV["MASTER_TTS_MODE"] = "transcendent"
        "voice0 at mainbus0: expressive speech selected; heavyweight engines and phrase performance enabled"
      end

      def voice_dilla
        ENV["MASTER_TTS_MODE"] = "classic"
        ENV["MASTER_TTS_PROFILE"] = "dilla"
        Voice::Policy.reload!
        "voice0 at mainbus0: Dilla profile selected; classic streaming speech with the effects rack and room"
      end

      def voice_timing
        timings = Voice::Speech.last_timings
        return "voice0 at mainbus0: no timing recorded yet; use /voice test or speak normally" if timings.empty?

        details = timings.sort_by { |stage, _| stage }.map do |stage, values|
          "#{stage}=#{values.fetch(:elapsed_ms)}ms"
        end
        "voice0 timing: #{details.join(' ')}"
      end

      def voice_test
        original_speak = ENV.fetch("MASTER_CLI_SPEAK", nil)
        begin
          ENV["MASTER_CLI_SPEAK"] = "1"
          voice_test_result
        ensure
          original_speak ? ENV["MASTER_CLI_SPEAK"] = original_speak : ENV.delete("MASTER_CLI_SPEAK")
        end
      end

      def voice_test_result
        ok = Voice::Playback.speak_now("MASTER voice test.")
        player = Voice::Playback.player
        return "voice0 at mainbus0: test failed, see /voice status for the last error" unless ok

        "voice0 at mainbus0: test passed, player #{player ? player.first : "none"}"
      end

      def voice_help
        "voice  voice on  voice off  voice natural  voice expressive  voice dilla  voice status  voice timing  voice test"
      end

      def voice_status
        player = Voice::Playback.player
        enabled = Voice::Playback.enabled?
        engine = Voice::Speech.synthesis_mode
        policy = Voice::Policy
        profile = policy.profile_name.empty? ? "natural" : policy.profile_name
        last_engine = Voice::Speech.last_engine
        detail = "last=#{last_engine}" unless last_engine.to_s.empty?
        error = [Voice::Speech.last_error, Voice::Playback.last_error].compact.map(&:to_s).find { |item| !item.empty? }
        error = error.to_s.gsub(/\s+/, " ").strip unless error.nil?
        [
          "voice0 at mainbus0: #{enabled ? "on" : "off"}",
          "player=#{player ? player.first : "none"} output=#{Voice::Playback.output_status} default=#{policy.single_voice_key} mode=#{engine} profile=#{profile} rate=#{policy.default_rate} pitch=#{policy.default_pitch}",
          detail,
          ("error=#{error}" if error && !error.empty?),
        ].compact.join("; ").gsub(/\s+/, " ").strip
      end

      def dispatch_narrate(ctx: nil)
        narrator = Voice::Narrator.instance
        case arg_for(ctx).downcase
        when "on"
          Voice::Narrator.instance(:bard).disable!
          narrator.enable!
          "narr0 at voice0: on, MASTER tells what it does as one running story, plainly"
        when "off"
          Voice::Narrator.instance(:bard).disable!
          narrator.disable!
          Voice::Playback.interrupt!("narration off")
          "narr0 at voice0: off, plain one-line speech"
        when "", "status"
          narration_status(narrator.status)
        else
          "narrate  narrate on  narrate off  narrate status"
        end
      rescue StandardError => e
        "narr0 at voice0: failed, #{e.class}: #{e.message}"
      end

      INCIDENT_USAGE = "incident  /incident add <what happened>  /incident list  /incident summary"

      # A private dated log kept on this machine: /incident add <text>, list, summary. See CLI::IncidentLog.
      def dispatch_incident(context: nil)
        verb, text = arg_for(context).split(" ", 2)
        handlers = { "add" => -> { incident_added(text) }, "list" => -> { incident_notes },
                     "summary" => -> { IncidentLog.summary } }
        handler = handlers[verb || "summary"]
        handler ? handler.call : INCIDENT_USAGE
      end

      def incident_notes = IncidentLog.list.then { |list| list.empty? ? IncidentLog.summary : list }

      def incident_added(text)
        entry = IncidentLog.add(text)
        return "incident0: nothing to keep; say what happened" unless entry

        "incident0: kept #{entry["at"][0, 16].tr("T", " ")}, on this machine only"
      end

      # Restart this session in place so edits to lib/ and data/ take effect. The conversation is saved,
      # speech stops first, and the process lock is dropped so the fresh bin/master takes it.
      def dispatch_reload
        Trace::Dmesg.status("master0", "reloading")
        Voice::Playback.interrupt!("reload")

        $stdin.cooked! if $stdin.tty?
        exec({ "MASTER_PROCESS_LOCK_FD" => nil }, File.join(Master::ROOT, "bin", "master"), *ARGV)
      rescue SystemCallError => e
        "reload failed, #{e.class}: #{e.message}"
      end

      # The lyrical teller of the story, on by default. On makes it the one voice that speaks; off
      # hands the story back to the plain narrator.
      def dispatch_bard(context: nil)
        bard = Voice::Narrator.instance(:bard)

        case arg_for(context).downcase
        when "on", "off" then bard_switch(bard, enable: arg_for(context).casecmp?("on"))
        when "", "status" then narration_status(bard.status).sub("narr0", "bard0")
        else "bard  bard on  bard off  bard status"
        end
      rescue StandardError => e
        "bard0 at voice0: failed, #{e.class}: #{e.message}"
      end

      def bard_switch(bard, enable:)
        if enable
          Voice::Narrator.instance.disable!
          bard.enable!
          return "bard0 at voice0: on, MASTER sings what it does as one continuous song"
        end

        bard.disable!
        Voice::Narrator.instance.enable!
        Voice::Playback.interrupt!("bard off")
        "bard0 at voice0: off, the plain narrator tells the story"
      end

      def narration_status(state)
        [
          "narr0 at voice0: #{state[:enabled] ? "on" : "off"}",
          "beats=#{state[:beats]} told=#{state[:told]} pending=#{state[:pending]} sentences/min=#{state[:sentences_last_minute]}",
          "model=#{state[:model] ? "live" : "template"} calls=#{state[:calls]} cost=$#{state[:cost_usd]} of $#{state[:max_cost_usd]}",
        ].join("\n")
      end

      def device_command(arg)
        case arg
        when "", "status" then Master::Device.status_lines.join("\n")
        when "battery" then Master::Device.battery.to_json
        when "camera" then Master::Device.camera_info.to_json
        when "sensors" then Master::Device.sensors.to_json
        when "audio" then Master::Device.audio_info.to_json
        when "wifi" then Master::Device.wifi_info.to_json
        when "volume" then Master::Device.volume.to_json
        when /\Atorch\s+(on|off)\z/ then Master::Device.torch($1 == "on").to_s
        when /\Aphoto\s+(.+)\z/
          Master::Device.camera_photo($1.strip).to_s
        when /\Arecord\s+(.+?)(?:\s+(\d+))?\z/
          Master::Device.microphone_record($1.strip, limit: $2 && Integer($2)).to_s
        when "record stop" then Master::Device.microphone_stop.to_s
        when /\Alocation(?:\s+(gps|network|passive))?\z/
          Master::Device.location(provider: $1).to_json
        else
          "doctor device  status|battery|camera|sensors|audio|wifi|volume|torch [on|off]|location [gps|network|passive]"
        end
      end

      def dispatch_clear(session, ctx: nil)
        session.clear!
        "context cleared"
      end

      def dispatch_sessions(session, ctx: nil)
        current = session.active_key
        keys = session.conversation_keys
        return "sessions0: none" if keys.empty?
        keys.map { |key| key == current ? "* #{key}" : "  #{key}" }.join("\n")
      end

      def dispatch_continue(session, ctx: nil)
        key = arg_for(ctx)
        key = session.active_key if key.empty?
        session.switch!(key)
        "session0: continued #{key}"
      rescue ArgumentError => e
        "session0: #{e.message}"
      end

      def dispatch_fork(session, ctx: nil)
        target = arg_for(ctx)
        target = nil if target.empty?
        key = session.fork!(target_key: target)
        session.switch!(key)
        "session0: forked #{key}"
      rescue ArgumentError => e
        "session0: #{e.message}"
      end

      def dispatch_undo(undo, ctx: nil) = undo_line("reverted", undo.undo!)

      # The Fold's mission lives under MASTER's root and /fix's under the
      # repository root (FixLoop#mission_root); status names each that exists.
      def dispatch_mission(root, ctx: nil)
        arg = arg_for(ctx)
        return "status mission" unless ["", "status"].include?(arg)

        missions = mission_roots(root).filter_map do |kind, at|
          record = Master::Fix::Mission.current(root: at)
          [kind, record] if record
        end
        return "mission0: none" if missions.empty?

        missions.map { |kind, record| mission_lines(kind, record) }.join("\n\n")
      rescue StandardError => e
        "mission0: #{e.class}: #{e.message}"
      end

      def mission_roots(root)
        fix_root = File.expand_path(root) == Master::ROOT ? Master::REPO_ROOT : root
        [["fold", root], ["fix", fix_root]].uniq { |_, at| File.expand_path(at) }
      end

      def mission_lines(kind, record)
        [
          "mission: #{record["id"]} (#{kind})",
          "state: #{record["state"]}",
          "stage: #{record["stage"]}",
          "model: #{record["model"]}",
          "effort: #{record["effort"]}",
          "operator_mode: #{record.dig("operator", "mode") || "repair"}",
          "operator_risk: #{record.dig("operator", "risk") || "unknown"}",
          "model_tier: #{Master::Operator::Mode.spec(record.dig("operator", "mode") || "repair")[:model_tier]}",
          "council_required: #{Master::Operator::Mode.spec(record.dig("operator", "mode") || "repair")[:council]}",
          "evidence_contract: #{Master::Operator::Mode.spec(record.dig("operator", "mode") || "repair")[:evidence]}",
          "goal: #{record["goal"]}",
          "attempt: #{record["attempt_count"]}",
          "retries: #{record["retry_count"]}",
          "next_wake: #{record["next_wake_at"] || "now"}",
          "wake_reason: #{record["wake_reason"] || "none"}",
          "lease: #{record["lease_owner"] || "none"} until #{record["lease_until"] || "none"}",
        ].join("\n")
      end

      def dispatch_runtime(root, ctx: nil)
        runtime = Ground::KnownGood.new(root:)
        case arg_for(ctx)
        when "", "status"
          record = runtime.current
          record ? "known-good: #{record["commit"]} promoted #{record["promoted_at"]}" : "known-good: none"
        when "promote"
          head, status = Master::Io::Exec.capture2e("git", "-C", root, "rev-parse", "--short", "HEAD")
          return "runtime promote: git unavailable" unless status.success?

          result = runtime.promote!(commit: head.strip, paths: [])
          result.ok? ? "known-good: promoted #{head.strip}" : result.message
        when "rollback"
          "runtime rollback requires --confirm"
        when "rollback --confirm"
          result = runtime.rollback!
          result.ok? ? result.value!.to_s : result.message
        else
          "status runtime  status runtime promote  status runtime rollback --confirm"
        end
      end

      def undo_line(verb, result) = result.ok? ? "#{verb}: #{result.value!}" : result.message

      # /orders and /soul. data/state.yml describes standing orders running
      # "via /orders" and data/soul.yml describes amendment as
      # `soul propose -> soul approve`; the amendment path the constitution
      # names has to be reachable from the runtime the constitution governs.
      def control_commands(standing, soul)
        {
          "orders" => command(:dispatch_orders, standing),
          "soul" => command(:dispatch_soul, soul),
        }
      end

      def dispatch_orders(standing, ctx: nil)
        arg = arg_for(ctx)
        case arg
        when "list", "" then standing.list
        when /\Aenable (.+)\z/ then standing.enable($1.strip)
        when /\Adisable (.+)\z/ then standing.disable($1.strip)
        when /\Aadd (.+)\z/ then add_order(standing, $1)
        when "run" then run_due_orders(standing)
        when /\Areset (.+)\z/ then standing.reset($1.strip)
        when /\Aconsent (\S+)\z/ then Master::Ground::Tool::Domain.grant($1)
        when /\Arevoke (\S+)\z/ then Master::Ground::Tool::Domain.revoke($1)
        else ORDERS_USAGE
        end
      end

      # key=value pairs, each value running to the next known key, so a verify
      # or a command keeps its spaces and its own `VAR=value` words.
      ORDER_KEYS = { "name" => :name, "cmd" => :command, "domain" => :domain, "wake" => :trigger,
                     "every" => :interval_s, "verify" => :verify, "owner" => :owner }.freeze

      ORDERS_USAGE = "usage: /orders  /orders enable|disable|reset <name>  /orders run\n" \
                     "       /orders consent|revoke <domain>\n" \
                     "       /orders add name=<n> [domain=<d>] [wake=scheduled|heartbeat] [every=<s>] " \
                     "[verify=<argv>] [cmd=<text>]"

      def add_order(standing, text)
        pairs = text.split(/\s+(?=(?:#{ORDER_KEYS.keys.join("|")})=)/).map { |pair| pair.split("=", 2) }
        fields = pairs.filter_map { |key, value| [ORDER_KEYS[key], value.to_s.strip] if ORDER_KEYS[key] }.to_h
        return ORDERS_USAGE unless fields[:name]

        fields[:owner] ||= begin
          paired = Fiber[:master_pair_subject].to_s
          paired = Master::Device::Agent.owner_subject(root: Master::ROOT) if paired.empty? && defined?(Master::Device::Agent)
          paired.empty? ? "operator" : paired
        end
        standing.upsert(**fields)
      end

      def run_due_orders(standing)
        results = standing.run_due!
        return "no orders due" if results.empty?
        results.map { |r| "#{r[:name]}: #{r[:result].ok? ? "ok" : r[:result].message}" }.join("\n")
      end

      # /soul law is the executable law's portable contract: the constitution
      # read as what an external agent must present.
      def dispatch_soul(soul, ctx: nil)
        arg = arg_for(ctx)
        word, rest = subcommand(ctx)
        return dispatch_law(ctx: rest) if word == "law"

        case arg
        when "", "show" then soul.summary
        when "version", "changelog" then soul.changelog
        when "diff" then soul.diff
        when "approve" then soul.approve
        when "reject" then soul.reject
        when "rollback" then soul.rollback
        when /\Apropose (.+)\z/ then soul.propose($1.strip)
        else "soul  soul version  soul diff  soul approve  soul reject  soul rollback  soul propose <rationale>  soul law"
        end
      end

      def dispatch_documents(_root, agent, ctx: nil)
        return "documents0 at master0: local operator only" if Fiber[:master_visitor]
        return "documents0 at master0: no active vision model" unless agent

        args = Shellwords.split(arg_for(ctx))
        action = args.shift.to_s.downcase
        return help_text("documents") if action.empty? || action == "help"
        return "documents0 at master0: usage: /documents analyze [directory] [--max-pages N]" unless action == "analyze"

        directory = args.first&.start_with?("--") ? "photos" : (args.shift || "photos")
        limit = Master::Io::DocumentArchive::DEFAULT_MAX_PAGES
        until args.empty?
          option = args.shift
          case option
          when "--max-pages"
            value = args.shift
            return "documents0 at master0: --max-pages needs an integer" unless value&.match?(/\A\d+\z/)
            limit = value.to_i
          else
            return "documents0 at master0: unexpected argument #{option.inspect}"
          end
        end

        result = Master::Io::DocumentArchive.new(agent:).analyze(directory:, max_pages: limit)
        result.ok? ? result.value!.fetch(:rendered) : result.message.to_s
      rescue ArgumentError => e
        "documents0 at master0: invalid arguments - #{e.message}"
      rescue StandardError => e
        "documents0 at master0: FAILED #{e.class}: #{e.message}"
      end

      # /laws — the corpus, one line each, because the instruction every agent
      # is given is to read the law before writing, and the only way to do that
      # was a YAML one-liner in CLAUDE.md that iterated the wrong shape for months.
      #
      # A list, not a copy: it reads data/laws.yml at call time, the same file
      # `bin/operator laws <ID>` prints a card from. An argument filters by id or
      # name, so `/laws guard` narrows to the laws that govern guard clauses.
      #
      # Read-only on purpose. The verb that enforces them is /fix, and its
      # --dry-run reading writes nothing. A second verb that scans and fixes would be the
      # same pipeline under another name.
      def dispatch_laws(root, ctx: nil)
        filter = arg_for(ctx).downcase
        return dispatch_law_sources(root) if filter == "sources"
        return dispatch_law_index if filter == "index"

        laws = Master.law_entries(root:)
        rows = laws.select do |law|
          next true if filter.empty?

          "#{law["id"]} #{law["name"]}".downcase.include?(filter)
        end
        return "laws: nothing matches #{filter.inspect} in #{laws.size} declared" if rows.empty?

        require File.join(Master::ROOT, "law", "definition") unless defined?(::Law)
        ::Law.load_all(File.join(Master::ROOT, "law")) if ::Law.definitions.empty?

        lines = rows.map do |law|
          kind = law_enforcement(::Law.definitions[law["id"].to_s.to_sym])
          format("%-28s %-10s %-8s %s", law["id"], law["tier"], law["severity"], kind)
        end
        ["#{rows.size} of #{laws.size} laws - bin/operator laws <ID> for one in full", *lines].join("\n")
      end

      def dispatch_law_index
        require File.join(Master::ROOT, "law", "definition") unless defined?(::Law)
        ::Law.load_all(File.join(Master::ROOT, "law")) if ::Law.definitions.empty?
        rows = ::Law::Index.validate!
        lifecycle = rows.group_by { |row| row["lifecycle"] }.transform_values(&:size)
        proof = rows.group_by { |row| row["proof"] }.transform_values(&:size)
        universal = rows.count { |row| row["law_scope"] == "universal" }

        [
          "laws: executable index",
          "  laws: #{rows.size}",
          "  universal_laws: #{universal}",
          "  lifecycle: #{lifecycle.sort.map { |state, count| "#{state}=#{count}" }.join(", ")}",
          "  proof: #{proof.sort.map { |kind, count| "#{kind}=#{count}" }.join(", ")}",
          "  index: valid",
        ].join("\n")
      rescue StandardError => e
        "laws0: executable index failed - #{e.class}: #{e.message}"
      end

      def dispatch_law_sources(root)
        audit = Master::Review::Scan::LawRegistryAudit.new(root:).call
        drift = audit.source_drift

        integrity_errors = audit.catalogue_integrity_errors
        [
          "laws: source drift",
          "  yaml_only: #{drift[:yaml_only].size}",
          *drift[:yaml_only].map { |id| "    #{id}" },
          "  law_only: #{drift[:law_only].size}",
          *drift[:law_only].map { |id| "    #{id}" },
          "  registry_only: #{drift[:registry_only].size}",
          *drift[:registry_only].map { |id| "    #{id}" },
          "  catalogue_integrity: #{integrity_errors.empty? ? 'valid' : 'blocked'}",
          "  catalogue_drift_items: #{audit.catalogue_drift.values.sum(&:size)}",
          "  declared_gap_entries: #{audit.declared_catalogue_gaps.size}",
          "  declared_unmapped_entries: #{audit.declared_unmapped_entries.size}",
          "  executable_trace_debt: #{audit.trace_debt.size}/#{audit.trace_ceiling}",
          *integrity_errors.map { |error| "    #{error}" },
        ].join("\n")
      rescue StandardError => e
        "laws0: source audit failed - #{e.class}: #{e.message}"
      end

      # A law absent from law/ is enforced by a scan detector in the registry;
      # a law/ law with no detect, ask or practice block is declared only.
      def law_enforcement(law)
        return "detector" unless law

        kind = [("detector" if law.scannable?), ("semantic" if law.ask), ("practice" if law.practice)].compact.join("+")
        kind.empty? ? "declared" : kind
      end

      # /why — one law explained from law/ and data/laws.yml, and from the
      # model only when nothing local matches.
      def dispatch_why(agent:, root:, memory: nil, ctx: nil)
        law = arg_for(ctx)
        return "usage: /why <law|path|scan_rule|anti_pattern|style.key|receipt>" if law.empty?

        local = Trace::WhyExplainer.new(root:).explain(law)
        return local if %w[receipt delivery_receipt].include?(law.downcase)
        answer = local || agent.ask_once(Voice::Personality.why_prompt(law))
        receipt = Ground::BootReceipt.session(root:, agent:, memory:)
        return answer if receipt.empty?

        [answer, Ground::BootReceipt.session_line(receipt)].compact.join("\n")
      end

      def arg_for(ctx) = ctx.to_h.fetch(:args, "").to_s.strip
      def command(method, *args, **kwargs) = Command.new(self, method, *args, **kwargs)
      alias cmd command
    end
  end
end
