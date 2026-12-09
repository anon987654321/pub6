# frozen_string_literal: true

require "digest"
require "open3"
require "socket"
require_relative "repair_journal"
require_relative "inspection_commands"

module Master
  class CLI
    include InspectionCommands

    HELP = <<~HELP
      usage: master [command] [paths]
        (none)   interactive session; also /fix, /check, /status, /prompt, /tts, /listen, /quit
        /ask TEXT   public conversation through discovered external compute; no project context
        /auth [claude|chatgpt|grok|glm]   subscription status or provider-owned login
        fix      exhaustive repair of every file in scope until plateau
        resume   resume the unfinished repair on this checkout and revision
        check    run the detectors only; no model, no changes
        deploy TARGET [--plan]   inspect local release admission
        deploy APP --release [--migrate]   build, boot and verify off-host, then release one Rails app to vm23 under its lock; --migrate backs up and applies pending migrations first
        deploy master --stage DIRECTORY   stage native MASTER source off-host; no deployment
        deploy master --verify-stage DIRECTORY SHA   verify staged bytes against an exact Git commit
        lint     scan explicitly named files, including external build outputs
        prompt   print constitution (--full includes law corpus; --spoken [SECTION] for reading)
        law      list IDs; law ID ... prints full entries; --search TERM, --related ID, --audit, --sources, --evidence [ID ...], --diff REF
        status   show constitution, model, voice and detector state
        voice render PATH [cli|web]   render the original Lysbue WAV off-host
        voice speech PATH [en|nb]   render spoken stdin through the historical house DSP
        voice say [en|nb] -- TEXT   render and play TEXT as the live terminal voice does
        /chime   play the original Lysbue sound locally
        agent-contracts --check | --write   verify or regenerate native agent instructions
        sandbox [--images] [--json]   inspect the development toolchain; no installation
        models plan | prepare [--auto] | verify [--auto] | benchmark [--full] MODEL ... | adherence [MODEL]   local model readiness
        research SOURCE PUBLIC WORDS   discover public metadata; codepen takes no query
        research claims FILE   inspect a local cumulative evidence register
        browsers plan|prepare|verify [lightpanda] [obscura]   native browser readiness
        browse URL [--engine static|lightpanda|compare] [--select CSS] [--next CSS --pages N]   observe public pages
        photo-review PNG PNG ...   compare explicitly selected local photographs
        capture RAILS/APP [--limit N]   crawl and photograph an app for the screen council; no model
        council-tally BALLOTS.json   qualify candidates: a measured cause, two KEEP and no REJECT
        probe URL SELECTOR ... [--width N] [--theme dark|light]   measure elements and the rules that style them, locally
        grep REGEX [PATH ...]   search tracked text files in Ruby, bounded and counted
        affected   test commands the working change most likely touches; not proof
        web      start the authenticated local browser face
      MASTER_MODEL=provider:model chooses the model (#{Provider::PRESETS.keys.join(', ')})
      Bare interactive startup uses free routes (oxllm, freellmpool, OpenRouter free); MASTER_AUTO_INSTALL_MODELS=1 allows local models
      A missing freellmpool starts through uvx; MASTER_START_GATEWAYS=0 disables this
      MASTER_YES=1 approves non-destructive commands without asking
      MASTER_TTS=0 silences speech, which is on by default in a terminal
    HELP

    NO_MODEL = "none configured; set MASTER_MODEL=provider:model"
    def self.no_route
      require "uri"
      require_relative "public_compute"
      gateways = PublicCompute::GATEWAYS.map { |name, base, *| "#{name} (#{URI(base).host}:#{URI(base).port})" }
      "no free route reachable: start #{gateways.join(' or ')}, set OPENROUTER_API_KEY, or /auth; " \
        "MASTER_AUTO_INSTALL_MODELS=1 allows local models"
    end

    def self.start(argv)
      if argv == ["web"]
        require_relative "web"
        return Web.start
      end

      if %w[agent-contracts sandbox lint check prompt law models browsers research browse photo-review capture council-tally probe grep affected deploy voice help -h --help].include?(argv.first)
        return new(provider: nil, voice: nil).dispatch(argv)
      end

      new.dispatch(argv)
    end

    def initialize(io: $stdout, input: $stdin, env: ENV, root: nil, provider: :env, voice: :env, state_dir: nil)
      @boot_started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      @io = io
      @input = input
      @env = env
      @explicit_lead = !env["MASTER_MODEL"].to_s.strip.empty?
      @root = root || project_root
      @state_dir = state_dir
      @ledger = Ledger.new(dir: state_dir)
      @tools = Tools.new(root: @root, ledger: @ledger, confirm: method(:confirm))
      @provider_from_env = provider == :env
      @provider = configured_provider(provider)
      @voice = voice == :env ? Voice.from_env(env) : voice
      @conversation = nil
    end

    FINISHED_COMMANDS = {
      "fix" => :fix, "resume" => :resume, "check" => :check, "deploy" => :deploy,
      "lint" => :lint, "voice" => :render_voice, "models" => :prepare_models,
      "capture" => :capture, "council-tally" => :council_tally, "probe" => :probe,
      "grep" => :repo_grep, "affected" => :affected
    }.freeze

    def dispatch(argv)
      command, *paths = argv
      case command
      when nil then repl
      when "prompt" then show_prompt(paths)
      when "law" then law(paths)
      when "status" then status
      when "agent-contracts" then agent_contracts(paths)
      when "sandbox" then sandbox(paths)
      when "research" then finish(research(paths))
      when "browse" then finish(browse(paths))
      when "browsers" then finish(browsers(paths))
      when "photo-review" then photo_review(paths)
      when "help", "-h", "--help" then show(HELP)
      else dispatch_finished(command, paths)
      end
    end

    def dispatch_finished(command, paths)
      handler = FINISHED_COMMANDS[command]
      return finish(send(handler, paths)) if handler

      Log.out("master", "unknown command #{command}; see master help")
      1
    end

    def resume(paths) = fix(paths, resume_only: true)

    def research(paths)
      require_relative "research"
      Research.new(env: @env, io: @io, ledger: @ledger).run(paths)
    end

    def browsers(paths)
      require_relative "browser_engines"
      BrowserEngines.new(env: @env, io: @io).run(paths)
    end

    def browse(paths)
      require_relative "browser"
      Browser.new(env: @env, io: @io, ledger: @ledger).run(paths)
    end

    def deploy(args)
      return Result.new(status: "REFUSED", reason: "deploy is prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)
      require_relative "rails_release"
      staged = deploy_master(args)
      return staged if staged
      if [["--release"], %w[--release --migrate]].include?(args.drop(1))
        sha = Deploy::RailsRelease.new(root: @root, app: args.first, io: @io, ledger: @ledger, migrate: args.include?("--migrate")).run
        return Result.new(status: "PASS", reason: "#{args.first} released at #{sha}; health verified after restart", reply: "")
      end
      unless args.size.between?(1, 2) && (args.size == 1 || args.last == "--plan")
        return Result.new(status: "REFUSED", reason: "usage: deploy TARGET [--plan] | deploy APP --release | deploy master --stage DIRECTORY | deploy master --verify-stage DIRECTORY SHA", reply: "")
      end

      require_relative "release_plan"
      Deploy::ReleasePlan.new(root: @root, io: @io).run(args.first)
      Result.new(status: "INCONCLUSIVE", reason: "local release plan only; release Rails apps one at a time with deploy APP --release", reply: "")
    rescue ArgumentError, KeyError, SystemCallError, Psych::Exception => e
      Result.new(status: "REFUSED", reason: e.message, reply: "")
    rescue Deploy::RailsRelease::Failure => e
      Result.new(status: "FAIL", reason: e.message, reply: "")
    end

    def deploy_master(args)
      return unless args.first == "master" && %w[--stage --verify-stage].include?(args[1])

      require_relative "master_release"
      release = Deploy::MasterRelease.new(root: @root)
      if args[1] == "--stage" && args.size == 3
        directory = release.stage(args.last)
        Result.new(status: "INCONCLUSIVE", reason: "source staged at #{directory}; remote identity, compatible runtime, activation and rollback unverified", reply: "")
      elsif args[1] == "--verify-stage" && args.size == 4
        manifest = release.verify(args[2], revision: args[3])
        Result.new(status: "INCONCLUSIVE", reason: "#{manifest.fetch(:files).size} staged files verified at #{manifest.fetch(:revision)}; live deployment unverified", reply: "")
      end
    end

    def fix(paths, resume_only: false)
      return Result.new(status: "REFUSED", reason: "/fix is prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)

      return Result.new(status: "REFUSED", reason: "resume takes no paths", reply: "") if resume_only && !paths.empty?
      if !resume_only && !local_models? && !@provider && @env["MASTER_LOCAL_MODELS"].to_s.strip.empty?
        return Fix.new(root: @root, tools: @tools, ledger: @ledger).run(paths)
      end

      RepairJournal.new(root: @root, base: state_dir).run(paths, resume_only:) do |journal, ledger|
        journal.checkpoint("model preflight")
        if local_models?
          with_local_models(auto: true, propagate_consumer_errors: true) do
            repair_with_model(repair_lead(Provider.from_env(@env, local_only: true)), journal, ledger)
          end
        else
          repair_with_model(repair_lead(@provider), journal, ledger)
        end
      end
    rescue Interrupt
      Result.new(status: "INCONCLUSIVE", reason: "repair interrupted; checkpoint and preimages retained", reply: "")
    rescue Provider::Error, RepairJournal::Error, ArgumentError, SystemCallError, IOError => e
      Result.new(status: "INCONCLUSIVE", reason: e.message, reply: "")
    end

    def repair_lead(default)
      preferences = @env["MASTER_LOCAL_MODELS"].to_s.strip
      return default if preferences.empty? || !@env["MASTER_MODEL"].to_s.strip.empty?

      require_relative "model_probe"
      ModelProbe.new(env: @env, io: @io).select_lead(preferences.split(","))
    end

    def repair_with_model(model, journal, ledger)
      if model.is_a?(Provider) && !model.local_repair?(@env) && !model.attended_repair?(@env)
        Log.out("fix", "unverified model refused; repair requires local inference or an authorized attended relay")
        model = nil
      end
      unless model
        return Result.new(status: "INCONCLUSIVE", reason: "local repair model unavailable; admitted repair retained", reply: "") if journal.scope

        return Fix.new(root: @root, tools: @tools, ledger: @ledger).run(journal.args)
      end

      if model.is_a?(Provider)
        require_relative "model_probe"
        model = admit_repair_lead(model, ledger)
        unless model
          reason = "provider failed synthetic repair admission; no repository repair attempted"
          journal.pause(reason)
          return Result.new(status: "INCONCLUSIVE", reason: reason, reply: "")
        end
      end

      journal.checkpoint("repair setup")
      repair_with_journal(journal.args, model, journal, ledger)
    end

    # Fail over only before repository access. Never replay a partly executed
    # repair or move its history to another provider after a transport failure.
    def admit_repair_lead(model, ledger)
      probe = ModelProbe.new(env: @env, io: @io)
      admit = lambda do |candidate|
        passed = probe.repair_admission(candidate)
        ledger.record(tool: "repair_probe", target: candidate.label, ok: passed,
                      output: passed ? "synthetic read, edit and behavior verified" : "synthetic repair not established")
        passed
      end
      return model if admit.call(model)
      return if @explicit_lead || model.name != "ollama"

      installed = Provider.installed_local_models
      preferences = @env["MASTER_LOCAL_MODELS"].to_s.split(",").map(&:strip).reject(&:empty?)
      preferences = installed.sort if preferences.empty?
      failed = Provider.canonical_ollama_name(model.model)
      candidates = preferences.map { |name| Provider.canonical_ollama_name(name) }
                              .uniq.select { |name| name != failed && installed.include?(name) }
      probe.select_lead(candidates, &admit)
    end

    def prepare_models(args)
      if args.first == "adherence"
        require_relative "model_probe"
        return ModelProbe.new(env: @env, io: @io).adherence(args.drop(1))
      end
      if args.first == "benchmark"
        require_relative "model_probe"
        return ModelProbe.new(env: @env, io: @io).benchmark(args.drop(1))
      end

      require_relative "local_runtime"
      return LocalRuntime.new(env: @env, io: @io).plan if args == ["plan"]
      unless %w[prepare verify].include?(args.first) && [[], ["--auto"]].include?(args.drop(1))
        return Result.new(status: "REFUSED", reason: "usage: master models plan | prepare [--auto] | verify [--auto] | benchmark [--full] MODEL ... | adherence [MODEL]", reply: "")
      end

      return with_local_models(auto: args.include?("--auto")) if args.first == "prepare"

      require_relative "model_probe"
      with_local_models(auto: args.include?("--auto")) { ModelProbe.new(env: @env, io: @io).run }
    end

    def with_local_models(auto:, propagate_consumer_errors: false, lead_only: false)
      require_relative "local_runtime"
      previous = @env
      runtime = LocalRuntime.new(env: @env, io: @io)
      options = { auto: auto, propagate_consumer_errors: propagate_consumer_errors }
      options[:lead_only] = true if lead_only
      runtime.prepare(**options) do |configured, prepared|
        @env = configured
        block_given? ? yield : prepared
      end
    ensure
      @env = previous
    end

    def repair_with_journal(paths, model, journal, ledger)
      tools = Tools.new(root: @root, ledger: ledger, confirm: method(:confirm), journal: journal)
      council = Provider.council_from_env(@env)
      perception = Perception.from_env(root: @root, ledger: ledger, env: @env, council: council)
      context = @env.fetch("MASTER_REPAIR_CONTEXT", "full")
      raise ArgumentError, "MASTER_REPAIR_CONTEXT must be full or indexed" unless %w[full indexed].include?(context)

      indexed = context == "indexed"
      Log.out("fix", "indexed law retrieval rehearsal; exhaustive acceptance not established") if indexed
      agent = -> { Agent.new(provider: model, tools: tools, ledger: ledger, full_prompt: true,
                             max_steps: Agent::FIX_MAX_STEPS, council: council, perception: perception, indexed_prompt: indexed) }
      capture = ->(app) { RailsCapture.new(root: @root, app:, ledger:, io: @io).run }
      outcome = Fix.new(root: @root, tools: tools, ledger: ledger, agent: agent, perception: perception,
                        council: council, journal: journal, capture:,
                        max_passes: Integer(@env.fetch("MASTER_FIX_MAX_PASSES", Fix::DEFAULT_MAX_PASSES))).run(paths)
      return outcome unless indexed && outcome.status == "PASS"

      Result.new(status: "INCONCLUSIVE", reason: "indexed rehearsal: #{outcome.reason}; exhaustive law coverage unproved", reply: outcome.reply)
    end

    def status(repair: true, model_label: nil)
      c = Constitution.load
      Log.out("master", "constitution #{c.version} sha #{c.digest}, #{c.principle_names.size} principles", io: @io)
      Log.out("master", "model #{model_label || (@provider ? @provider.label : NO_MODEL)}", io: @io)
      Log.out("master", "voice #{@voice ? @voice.engine : 'off'}", io: @io)
      Log.out("master", "#{Law.all.size} detectors; root #{@root}; receipts #{state_dir}", io: @io)
      repair_status if repair
      0
    end

    def repair_status
      state = RepairJournal.current(base: state_dir)
      return unless state

      phase = state.fetch("phase")
      detail = phase == "finished" ? "last repair #{state.fetch("status")}" : "last checkpoint #{phase}; not proof of a live process"
      detail += " after #{state.fetch('interrupted_phase')}" if phase == "interrupted"
      detail += " at #{state['head'].to_s[0, 7]}" unless state["head"].to_s.empty?
      Log.out("fix", plain_terminal(detail), io: @io)
    rescue RepairJournal::Error, KeyError => e
      Log.out("fix", "INCONCLUSIVE #{e.message}", io: @io)
    end

    # Browser requests share the same agent and detectors, but cannot mutate
    # the checkout or invoke a shell. A browser session owns its own history.
    def browser_turn(line, allow_check: true, session: nil, upstream: false)
      case line
      when "/status"
        status(repair: allow_check, model_label: ("off-host conversation configured; availability unverified" if upstream))
        Result.new(status: "PASS", reason: "runtime status observed", reply: "")
      when "/check MASTER"
        allow_check ? check(["MASTER"]) : Result.new(status: "REFUSED", reason: "scans are disabled on the public service", reply: "")
      when "/prompt", "/prompt --full"
        show(Constitution.load.system_prompt(full: line.end_with?("--full")))
        Result.new(status: "PASS", reason: "constitution shown", reply: "")
      when %r{\A/law(?:\s+[A-Z][A-Z0-9_]*?)*\z}
        code = law(line.split.drop(1))
        Result.new(status: code.zero? ? "PASS" : "INCONCLUSIVE", reason: "law lookup", reply: "")
      when "/quit", "/exit"
        @browser_conversations&.delete(session)
        Result.new(status: "PASS", reason: "conversation ended", reply: "")
      when "/help"
        commands = "/status, /prompt [--full], /law [ID ...], /help, /listen, /tts, /quit"
        commands += ", /check MASTER" if allow_check
        model = if upstream
                  "ordinary text uses the configured off-host runtime"
                elsif @provider
                  "ordinary text uses the configured read-only model"
                else
                  "conversation model unavailable on this service"
                end
        Result.new(status: "PASS", reason: "browser commands", reply: "#{commands}; #{model}.")
      when %r{\A/}
        Result.new(status: "REFUSED", reason: "use the local CLI for this command", reply: "")
      else
        return Result.new(status: "INCONCLUSIVE", reason: NO_MODEL, reply: "") unless @provider

        @browser_conversations ||= {}
        now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        @browser_conversations.delete_if { |_, entry| now - entry.fetch(:last) > 3600 }
        if !@browser_conversations.key?(session) && @browser_conversations.size >= 8
          return Result.new(status: "REFUSED", reason: "browser conversation limit reached; close an existing session", reply: "")
        end

        entry = (@browser_conversations[session] ||= { agent: new_agent(read_only: true), last: now })
        entry[:last] = now
        entry.fetch(:agent).run(line, scope: "read-only browser conversation")
      end
    end

    private

    def configured_provider(provider)
      return provider unless provider == :env

      return nil if ProductionHost.detected?(env: @env)

      Provider.from_env(@env, local_only: @env["MASTER_MODEL"].to_s.strip.empty?)
    rescue Provider::Error => e
      Log.out("model", e.message, io: @io)
      nil
    end

    def repl
      boot_identity
      if keyless_boot?
        public_compute.discover
        if public_compute.available?
          @deferred_local = local_models?
          Log.out("model", "free routes discovered; messages go out as public text", io: @io)
        elsif local_models?
          outcome = prepare_terminal_lead { repl_loop }
          return outcome if outcome.is_a?(Integer)

          Log.out("model", "#{outcome.status} #{outcome.reason}", io: @io)
        end
      end
      repl_loop
    end

    def prepare_terminal_lead
      Log.out("model", "preparing local lead; no API key required", io: @io)
      with_local_models(auto: true, lead_only: true, propagate_consumer_errors: true) do
        @provider = configured_provider(:env)
        if @provider && @provider.local_repair?(@env)
          yield
        else
          @provider = nil
          Result.new(status: "INCONCLUSIVE", reason: "prepared lead is not admitted locally", reply: "")
        end
      end
    ensure
      @provider = nil
      @conversation = nil
    end

    def local_models? = Provider.local_models?(@env)

    def keyless_boot?
      @provider_from_env && !@provider && @input.tty? && @io.tty? &&
        %w[MASTER_MODEL MASTER_VISION_MODEL MASTER_COUNCIL_MODELS].all? { |key| @env[key].to_s.strip.empty? } &&
        !ProductionHost.detected?(env: @env)
    end

    def repl_loop(boot: true)
      boot_ready if boot
      while (line = prompt_line)
        break if %w[/quit /exit].include?(line)

        outcome = repl_turn(line)
        return outcome if outcome.is_a?(Integer)
      end
      0
    rescue Interrupt
      @io.puts
      0
    ensure
      @voice&.stop
    end

    def repl_turn(line)
      if @deferred_local && !line.empty? && !line.start_with?("/")
        return :continue if public_compute.greeting?(line) && public_reply(line)

        outcome = prepare_terminal_lead do
          @deferred_local = false
          converse(line)
          repl_loop(boot: false)
        end
        return outcome if outcome.is_a?(Integer)

        Log.out("model", "#{outcome.status} #{outcome.reason}", io: @io)
      else
        run_command(line)
      end
      :continue
    rescue Interrupt
      @voice&.stop
      Log.out("master", "interrupted", io: @io)
      :continue
    end

    def run_command(line)
      case line
      when "" then nil
      when %r{\A/resume\b} then finish(fix(line.split.drop(1), resume_only: true))
      when %r{\A/fix\b} then finish(fix(line.split.drop(1)))
      when %r{\A/check\b} then finish(check(line.split.drop(1)))
      when %r{\A/browsers\b} then finish(browsers(line.split.drop(1)))
      when %r{\A/deploy\b} then finish(deploy(line.split.drop(1)))
      when %r{\A/law(?:\s|\z)} then law(line.split.drop(1))
      when %r{\A/ask\s+\S} then public_reply(line.sub(%r{\A/ask\s+}, ""))
      when "/auth" then public_compute.auth_status
      when %r{\A/auth\s+(claude|chatgpt|grok|glm)\z} then Log.out("auth", public_compute.login(Regexp.last_match(1)) ? "login completed; inference unverified" : "login unavailable", io: @io)
      when "/status" then status
      when "/prompt" then show(Constitution.load.system_prompt(full: false))
      when %r{\A/prompt\s+--full\b} then show(Constitution.load.system_prompt(full: true))
      when "/tts" then toggle_voice
      when "/chime" then play_chime
      when "/listen" then listen
      when "/help" then show(HELP)
      else converse(line)
      end
    end

    def converse(line)
      return Log.out("model", "REFUSED: inference prohibited on production", io: @io) if ProductionHost.detected?(env: @env)
      unless @provider
        return public_reply(line) if @provider_from_env && (public_compute.greeting?(line) || !local_models?)

        return Log.out("model", "#{NO_MODEL}; /ask for public compute", io: @io)
      end

      @conversation ||= new_agent
      outcome = @conversation.run(line, scope: @root)
      if outcome.reply.to_s.empty? && outcome.status == "INCONCLUSIVE" && @provider_from_env && public_compute.greeting?(line)
        return public_reply(line)
      end
      @io.puts(outcome.reply)
      @voice&.speak(outcome.reply)
      finish(outcome)
    end

    def public_compute
      require_relative "public_compute"
      @public_compute ||= PublicCompute.new(env: @env, io: @io)
    end

    def public_reply(message)
      reply = public_compute.reply(message)
      unless reply
        Log.out("model", "INCONCLUSIVE: #{CLI.no_route}", io: @io)
        return false
      end

      @io.puts(reply)
      @voice&.speak(reply)
      true
    end

    def prompt_line
      @io.print(shell_prompt)
      @io.flush
      @input.gets&.strip
    end

    def boot_identity
      # A kernel banner, as OpenBSD dmesg opens: version, build, date, then where it runs.
      build = git_terminal("log", "-1", "--format=%h %ct")&.split
      @revision = build&.first
      stamp = build ? " ##{plain_terminal(@revision)}: #{Time.at(Integer(build[1])).strftime('%a %b %e %H:%M:%S %Z %Y')}" : ""
      @io.puts "MASTER #{File.read(File.join(ROOT, "VERSION")).strip}#{stamp}"
      @io.puts "    #{plain_terminal(@env['USER'] || Process.uid)}@#{plain_terminal(Socket.gethostname)}:#{plain_terminal(@root)}"
      @io.puts "ruby0 at master0: #{RUBY_DESCRIPTION}"
    end

    def boot_ready
      c = Constitution.load
      @io.puts "soul0 at master0: constitution #{c.version} sha #{c.digest}, #{c.principle_names.size} principles"
      @io.puts "law0 at master0: #{Law.all.size} detectors"
      @io.puts "model0 at master0: #{plain_terminal(model_line)}"
      @io.puts "voice0 at master0: #{@voice ? @voice.engine : 'off'}"
      @io.puts "mic0 at master0: #{plain_terminal(Voice.microphone(@env) || 'off')}"
      repair_status
      elapsed = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - @boot_started) * 1000).round
      @io.puts "root on #{plain_terminal(File.basename(@root))}#{@revision ? " (#{plain_terminal(@revision)})" : ""} boot #{elapsed}ms"
    end

    def model_line
      return @provider.label if @provider

      routes = @public_compute&.routes.to_a.map(&:label)
      return "#{routes.join(', ')} (public text)" if routes.any?

      @provider_from_env ? "no free route" : NO_MODEL
    end

    def shell_prompt
      cwd = Dir.pwd
      path = if cwd == @root || cwd.start_with?("#{@root}/")
               File.basename(@root) + cwd.delete_prefix(@root)
             else
               cwd
             end
      git = git_terminal("status", "--porcelain=v1", "--branch", "--untracked-files=normal")
      branch = git&.lines&.first&.delete_prefix("## ")&.strip&.split("...", 2)&.first
      branch = branch.delete_prefix("No commits yet on ") if branch
      branch = "detached" if branch == "HEAD (no branch)"
      branch = "#{branch}*" if branch && git.lines.drop(1).any?
      lane = @provider ? @provider.label.split(":", 2).last : (@public_compute&.label || (@public_compute&.available? ? "public" : "offline"))
      [plain_terminal(path), (plain_terminal(branch) if branch), "[#{plain_terminal(lane)}]", "$ "].compact.join(" ")
    end

    def git_terminal(*args)
      return if ProductionHost.detected?(env: @env)

      output, exit_code = ProcessRunner.capture(["git", "--no-optional-locks", "-C", @root, *args], cwd: @root, timeout: 2)
      output if exit_code.zero?
    rescue SystemCallError
      nil
    end

    def plain_terminal(value) = value.to_s.scrub.gsub(/[[:cntrl:]]/, "?")

    def show_prompt(args)
      constitution = Constitution.load
      return show(constitution.system_prompt(full: args.include?("--full"))) unless args.include?("--spoken")
      if args.first == "--spoken" && args.size <= 2 && !args[1].to_s.start_with?("-")
        return show(constitution.spoken_text(args[1]))
      end

      @io.puts "usage: master prompt [--full | --spoken [SECTION]]"
      2
    rescue KeyError
      @io.puts "prompt: unknown constitution section #{args[1]}"
      2
    end

    def show(text)
      @io.print(text)
      0
    end

    def new_agent(full_prompt: false, max_steps: Agent::DEFAULT_MAX_STEPS, read_only: false)
      council = Provider.council_from_env(@env) unless read_only
      Agent.new(provider: @provider, tools: @tools, ledger: @ledger,
                full_prompt: full_prompt, max_steps: max_steps, read_only: read_only, council: council)
    end

    def finish(outcome)
      Log.out("master", "#{outcome.status} #{outcome.reason}")
      @voice&.speak("#{outcome.status.downcase}. #{outcome.reason}") if outcome.reply.to_s.empty?
      EXIT_CODES.fetch(outcome.status)
    end

    def render_voice(args)
      return Result.new(status: "REFUSED", reason: "voice rendering prohibited on production", reply: "") if ProductionHost.detected?(env: @env)
      return render_speech(args.drop(1)) if args.first == "speech"
      return play_speech(args.drop(1)) if args.first == "say"

      unless args.size.between?(2, 3) && args.first == "render" && %w[cli web].include?(args.fetch(2, "cli"))
        return Result.new(status: "REFUSED", reason: "usage: master voice render PATH [cli|web]", reply: "")
      end

      require_relative "voice_sound"
      path = File.expand_path(args[1])
      bytes = Voice::BootSound.render_file(path, surface: args.fetch(2, "cli").to_sym, env: @env)
      Result.new(status: "PASS", reason: "rendered #{bytes} WAV bytes at #{path}; audible quality unverified", reply: "")
    rescue ArgumentError, SystemCallError, IOError => e
      Result.new(status: "INCONCLUSIVE", reason: e.message, reply: "")
    end

    def render_speech(args)
      unless args.size.between?(1, 2) && %w[en nb].include?(args.fetch(1, "en"))
        return Result.new(status: "REFUSED", reason: "usage: master voice speech PATH [en|nb]", reply: "")
      end

      require_relative "voice_speech"
      text = @input.read(Voice::MAX_SPEECH_BYTES + 1).to_s
      path = File.expand_path(args.first)
      bytes = Voice::Speech.render_file(path, text: text, language: args.fetch(1, "en"), env: @env)
      Result.new(status: "PASS", reason: "rendered #{bytes} speech WAV bytes at #{path}; audible quality unverified", reply: "")
    end

    # The live terminal voice runs this in its own process group.
    def play_speech(args)
      unless args.size >= 3 && %w[en nb].include?(args.first) && args[1] == "--"
        return Result.new(status: "REFUSED", reason: "usage: master voice say [en|nb] -- TEXT", reply: "")
      end

      require_relative "voice_speech"
      Voice::Speech.play(args.drop(2).join(" "), language: args.first, env: @env)
      Result.new(status: "PASS", reason: "reply played; audible quality unverified", reply: "")
    end

    def play_chime
      return Log.out("voice", "REFUSED: chime prohibited on production", io: @io) if ProductionHost.detected?(env: @env)
      return Log.out("voice", "REFUSED: interactive terminal required", io: @io) unless @input.tty?

      @voice&.stop
      require_relative "voice_sound"
      played = Voice::BootSound.play(env: @env)
      Log.out("voice", played ? "Lysbue player completed; audible quality unverified" : "INCONCLUSIVE: local chime disabled or player unavailable", io: @io)
    rescue SystemCallError, IOError => e
      Log.out("voice", "INCONCLUSIVE: #{e.message}", io: @io)
    end

    def listen
      return Log.out("voice", "REFUSED: microphone unavailable on production", io: @io) if ProductionHost.detected?(env: @env)
      return Log.out("voice", "REFUSED: an interactive terminal is required", io: @io) unless @input.tty?

      text = Voice.transcribe(env: @env, io: @io)
      return unless text

      @io.puts "voice0: #{plain_terminal(text)}"
      @io.print "voice0: send as conversation? [y/N] "
      @io.flush
      return unless @input.gets.to_s.strip.match?(/\Ay(es)?\z/i)

      # Speech is conversation, never a slash command or approval response.
      converse(text)
    end

    def toggle_voice
      @voice&.stop
      @voice = @voice ? nil : Voice.from_env(@env.to_h.merge("MASTER_TTS" => "1"))
      Log.out("voice", @voice ? "on: #{@voice.engine}" : "off")
    end

    def confirm(cmd)
      return true if @env["MASTER_YES"] == "1"
      return false unless @input.respond_to?(:tty?) && @input.tty?

      $stderr.print("tool0: approve: #{cmd} [y/N] ")
      @input.gets.to_s.strip.match?(/\Ay(es)?\z/i)
    end

    def project_root
      out, ok = Open3.capture2("git", "rev-parse", "--show-toplevel", err: File::NULL)
      ok.success? ? out.strip : Dir.pwd
    end

    def state_dir
      return @state_dir if @state_dir

      base = @env["XDG_STATE_HOME"] || File.join(Dir.home, ".local", "state")
      File.join(base, "master", "#{File.basename(@root)}-#{Digest::SHA256.hexdigest(@root)[0, 8]}")
    end
  end
end
