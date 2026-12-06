# frozen_string_literal: true

require "digest"
require "open3"
require_relative "repair_journal"

module Master
  class CLI
    HELP = <<~HELP
      usage: master [command] [paths]
        (none)   interactive session; also /fix, /check, /status, /prompt, /tts, /quit
        fix      exhaustive repair of every file in scope until plateau
        check    run the detectors only; no model, no changes
        lint     scan explicitly named files, including external build outputs
        prompt   print constitution (add --full for law corpus)
        status   show constitution, model, voice and detector state
        agent-contracts --check | --write   verify or regenerate native agent instructions
        sandbox [--images]   inspect the development toolchain; no installation
        photo-review PNG PNG ...   compare explicitly selected local photographs
        web      start the authenticated local browser face
      MASTER_MODEL=provider:model chooses the model (#{Provider::PRESETS.keys.join(', ')})
      MASTER_YES=1 approves non-destructive commands without asking
      MASTER_TTS=0 silences speech, which is on by default in a terminal
    HELP

    NO_MODEL = "none configured; set MASTER_MODEL=provider:model"

    def self.start(argv)
      if argv == ["web"]
        require_relative "web"
        return Web.start
      end

      if %w[agent-contracts sandbox lint check prompt photo-review help -h --help].include?(argv.first)
        return new(provider: nil, voice: nil).dispatch(argv)
      end

      new.dispatch(argv)
    end

    def initialize(io: $stdout, input: $stdin, env: ENV, root: nil, provider: :env, voice: :env)
      @io = io
      @input = input
      @env = env
      @root = root || project_root
      @ledger = Ledger.new(dir: state_dir)
      @tools = Tools.new(root: @root, ledger: @ledger, confirm: method(:confirm))
      @provider = configured_provider(provider)
      @voice = voice == :env ? Voice.from_env(env) : voice
      @conversation = nil
    end

    def dispatch(argv)
      command, *paths = argv
      case command
      when nil then repl
      when "fix" then finish(fix(paths))
      when "check" then finish(check(paths))
      when "lint" then finish(lint(paths))
      when "prompt" then show(Constitution.load.system_prompt(full: paths.include?("--full")))
      when "status" then status
      when "agent-contracts" then agent_contracts(paths)
      when "sandbox" then sandbox(paths)
      when "photo-review" then photo_review(paths)
      when "help", "-h", "--help" then show(HELP)
      else
        Log.out("master", "unknown command #{command}; see master help")
        1
      end
    end

    def fix(paths)
      model = @provider
      if model.is_a?(Provider) && !model.local_repair?(@env)
        Log.out("fix", "external or unverified gateway model refused; repair requires local inference")
        model = nil
      end
      return Fix.new(root: @root, tools: @tools, ledger: @ledger).run(paths) unless model
      return Result.new(status: "REFUSED", reason: "/fix is prohibited on vm23", reply: "") if ENV["MASTER_PRODUCTION"] == "1" || Socket.gethostname.split(".").first.downcase == "vm23"

      RepairJournal.new(root: @root, base: state_dir).run(paths) do |journal, ledger|
        repair_with_journal(paths, model, journal, ledger)
      end
    rescue Interrupt
      Result.new(status: "INCONCLUSIVE", reason: "repair interrupted; checkpoint and preimages retained", reply: "")
    rescue Provider::Error, RepairJournal::Error, ArgumentError, SystemCallError => e
      Result.new(status: "INCONCLUSIVE", reason: e.message, reply: "")
    end

    def repair_with_journal(paths, model, journal, ledger)
      tools = Tools.new(root: @root, ledger: ledger, confirm: method(:confirm), journal: journal)
      council = Provider.council_from_env(@env)
      agent = -> { Agent.new(provider: model, tools: tools, ledger: ledger, full_prompt: true,
                             max_steps: Agent::FIX_MAX_STEPS, council: council) }
      perception = Perception.from_env(root: @root, ledger: ledger, env: @env, council: council)
      Fix.new(root: @root, tools: tools, ledger: ledger, agent: agent, perception: perception,
              council: council, journal: journal).run(paths)
    end

    def check(paths)
      files = Scan.files(@root, paths.empty? ? Fix.core_paths(@root) : paths)
      scan = Scan.new(files, root: @root).run
      scan.findings.each { |f| Log.finding(f, io: @io) }
      scan.skipped.each { |path, reason| Log.out("law", "not scanned #{path}: #{reason}", io: @io) }
      gaps = scan.skipped.reject { |_, reason| reason == "law fixture, written to be caught" }
      measured = files.size - scan.skipped.size
      status = scan.findings.any? ? "FAIL" : measured.zero? || gaps.any? ? "INCONCLUSIVE" : "PASS"
      summary = "#{scan.findings.size} findings; #{measured} measured, #{gaps.size} unmeasured, #{scan.skipped.size - gaps.size} intentional fixtures"
      Result.new(status: status, reason: summary, reply: "")
    rescue ArgumentError, SystemCallError => e
      Result.new(status: "REFUSED", reason: e.message, reply: "")
    end

    # Build tools can check explicitly named artifacts outside the checkout.
    # No directory walk, model, write or implicit scope is permitted.
    def lint(paths)
      return Result.new(status: "REFUSED", reason: "lint requires explicit files", reply: "") if paths.empty?

      findings = []
      skipped = {}
      paths.map { |path| File.expand_path(path) }.uniq.each do |file|
        scan = Scan.new([File.basename(file)], root: File.dirname(file)).run
        scan.findings.each do |finding|
          finding.path = file
          findings << finding
          Log.finding(finding, io: @io)
        end
        scan.skipped.each { |_, reason| skipped[file] = reason }
      end
      skipped.each { |file, reason| Log.out("law", "not scanned #{file}: #{reason}", io: @io) }
      status = findings.any? ? "FAIL" : skipped.any? ? "INCONCLUSIVE" : "PASS"
      Result.new(status: status, reason: "#{findings.size} findings; #{skipped.size} unmeasured files", reply: "")
    end

    def photo_review(paths)
      if ENV["MASTER_PRODUCTION"] == "1" || Socket.gethostname.split(".").first.downcase == "vm23"
        return finish(Result.new(status: "REFUSED", reason: "photographic review is prohibited on vm23", reply: ""))
      end

      council = Provider.council_from_env(@env)
      perception = Perception.from_env(root: @root, ledger: @ledger, env: @env,
                                       council: council, photos_only: true)
      unless perception && council
        return finish(Result.new(status: "INCONCLUSIVE", reason: "configure MASTER_VISION_MODEL and three local MASTER_COUNCIL_MODELS", reply: ""))
      end

      review = perception.compare_photographs(paths)
      @io.puts JSON.pretty_generate(review)
      EXIT_CODES.fetch(review.fetch(:status))
    rescue Provider::Error, ArgumentError, SystemCallError => e
      finish(Result.new(status: "INCONCLUSIVE", reason: e.message, reply: ""))
    end

    def sandbox(args)
      unless [[], ["--images"]].include?(args)
        Log.out("sandbox", "usage: sandbox [--images]", io: @io)
        return 1
      end

      require_relative "sandbox"
      report = Sandbox.inspect_host(images: args.include?("--images"))
      report.each { |name, value| Log.out("sandbox", "#{name}: #{value}", io: @io) }
      EXIT_CODES.fetch(report.fetch(:status))
    end

    def agent_contracts(args)
      constitution = Constitution.load
      case args
      when ["--write"]
        constitution.write_contracts(@root)
      when ["--check"], []
        # Verify against the canonical source; no provider or model is needed.
      else
        Log.out("law", "usage: agent-contracts --check | --write", io: @io)
        return 1
      end
      errors = constitution.contract_errors(read: ->(path) do
        file = File.join(@root, path)
        File.file?(file) ? File.read(file, encoding: "UTF-8") : nil
      end)
      errors.each { |path| Log.out("law", "stale or missing agent contract: #{path}", io: @io) }
      Log.out("law", "constitution #{constitution.version} sha #{constitution.digest}: #{errors.empty? ? 'PASS' : 'FAIL'}", io: @io)
      errors.empty? ? 0 : 1
    end

    def status(repair: true)
      c = Constitution.load
      Log.out("master", "constitution #{c.version} sha #{c.digest}, #{c.principle_names.size} principles", io: @io)
      Log.out("master", "model #{@provider ? @provider.label : NO_MODEL}", io: @io)
      Log.out("master", "voice #{@voice ? @voice.engine : 'off'}", io: @io)
      Log.out("master", "#{Law.all.size} detectors; root #{@root}; receipts #{state_dir}", io: @io)
      repair_status if repair
      0
    end

    def repair_status
      state = RepairJournal.current(base: state_dir)
      return unless state

      phase = state.fetch("phase")
      detail = phase == "finished" ? state.fetch("status") : "last checkpoint #{phase}; not proof of a live process"
      detail += " after #{state.fetch('interrupted_phase')}" if phase == "interrupted"
      Log.out("fix", detail, io: @io)
    rescue RepairJournal::Error, KeyError => e
      Log.out("fix", "INCONCLUSIVE #{e.message}", io: @io)
    end

    # Browser requests share the same agent and detectors, but cannot mutate
    # the checkout or invoke a shell. A browser session owns its own history.
    def browser_turn(line, allow_check: true)
      case line
      when "/status"
        status(repair: allow_check)
        Result.new(status: "PASS", reason: "runtime status observed", reply: "")
      when "/check MASTER"
        allow_check ? check(["MASTER"]) : Result.new(status: "REFUSED", reason: "scans are disabled on the public service", reply: "")
      when "/help"
        Result.new(status: "PASS", reason: "browser commands", reply: "#{allow_check ? '/status, /check MASTER, /help' : '/status, /help'}; ordinary text uses the local model.")
      when %r{\A/}
        Result.new(status: "REFUSED", reason: "use the local CLI for this command", reply: "")
      else
        return Result.new(status: "INCONCLUSIVE", reason: NO_MODEL, reply: "") unless @provider

        @browser_conversation ||= new_agent(read_only: true)
        @browser_conversation.run(line, scope: "read-only browser conversation")
      end
    end

    private

    def configured_provider(provider)
      return provider unless provider == :env

      Provider.from_env(@env)
    rescue Provider::Error => e
      Log.out("model", e.message)
      nil
    end

    # /check with no argument scopes the core paths /fix would, or the whole tree.
    def repl
      status
      while (line = prompt_line)
        break if %w[/quit /exit].include?(line)

        run_command(line)
      end
      0
    end

    def run_command(line)
      case line
      when "" then nil
      when %r{\A/fix\b} then finish(fix(line.split.drop(1)))
      when %r{\A/check\b} then finish(check(line.split.drop(1)))
      when "/status" then status
      when "/prompt" then show(Constitution.load.system_prompt(full: false))
      when %r{\A/prompt\s+--full\b} then show(Constitution.load.system_prompt(full: true))
      when "/tts" then toggle_voice
      when "/help" then show(HELP)
      else converse(line)
      end
    end

    def converse(line)
      return Log.out("model", NO_MODEL) unless @provider

      @conversation ||= new_agent
      outcome = @conversation.run(line, scope: @root)
      @io.puts(outcome.reply)
      @voice&.speak(outcome.reply)
      finish(outcome)
    end

    def prompt_line
      @io.print("master> ")
      @input.gets&.strip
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
      base = @env["XDG_STATE_HOME"] || File.join(Dir.home, ".local", "state")
      File.join(base, "master", "#{File.basename(@root)}-#{Digest::SHA256.hexdigest(@root)[0, 8]}")
    end
  end
end
