# frozen_string_literal: true

require "digest"
require "open3"

module Master
  class CLI
    HELP = <<~HELP
      usage: master [command] [paths]
        (none)    interactive session, also as "repl"; slash commands:
                  /fix /check /status /prompt /tts /help /quit /exit
        fix       exhaustive repair of every file in scope until plateau
        check     run the detectors only; no model, no changes
        prompt    print constitution (add --full for law corpus)
        status    show constitution, model, voice and detector state
        web       start the authenticated local browser face
      MASTER_MODEL=provider:model chooses the model
        (#{Provider::PRESETS.keys.join(', ')})
      MASTER_YES=1 approves non-destructive commands without asking
      MASTER_TTS=0 silences speech, which is on by default in a terminal
    HELP

    NO_MODEL = "none configured; set MASTER_MODEL=provider:model"
    SLASH_COMMANDS = %w[/fix /check /status /prompt /help].freeze

    def self.start(argv)
      if argv == ["web"]
        require_relative "web"
        return Web.start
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
      @provider = provider == :env ? Provider.from_env(env) : provider
      @voice = voice == :env ? Voice.from_env(env) : voice
    end

    def dispatch(argv)
      command, *args = argv
      case command
      when nil, "repl" then repl
      when "fix" then finish(fix(args))
      when "check" then finish(check(args))
      when "prompt" then show(Constitution.load.system_prompt(full: args.include?("--full")))
      when "status" then status
      when "help", "-h", "--help" then show(HELP)
      else
        Log.out("master", "unknown command #{command}; see master help", io: @io)
        EXIT_CODES.fetch("FAIL")
      end
    end

    def fix(paths)
      agent = @provider && -> { new_agent(full_prompt: true, max_steps: Agent::FIX_MAX_STEPS) }
      Fix.new(root: @root, tools: @tools, ledger: @ledger, agent: agent).run(paths)
    end

    def check(paths)
      scan = Scan.new(Scan.files(@root, paths.empty? ? core_roots : paths), root: @root).run
      scan.findings.each { |f| Log.finding(f, io: @io) }
      scan.skipped.group_by { |path, reason| reason }.each do |reason, entries|
        Log.out("law", "skipped #{entries.size} files: #{reason}: #{entries.map(&:first).join(' ')}", io: @io)
      end
      summary = "#{scan.findings.size} findings in #{scan.files.size} files"
      Result.new(status: check_status(scan), reason: summary, reply: "")
    end

    def status
      c = Constitution.load
      Log.out("master", "constitution #{c.version} sha #{c.digest}, #{c.law_ids.size} law ids", io: @io)
      Log.out("master", "model #{@provider ? @provider.label : NO_MODEL}", io: @io)
      Log.out("master", "voice #{@voice ? @voice.engine : 'off'}", io: @io)
      Log.out("master", "#{Law.all.size} detectors; root #{@root}; receipts #{state_dir}", io: @io)
      0
    end

    # Browser requests share the same agent and detectors, but cannot mutate
    # the checkout or invoke a shell. A browser session owns its own history.
    def browser_turn(line)
      case line
      when "/status"
        status
        Result.new(status: "PASS", reason: "runtime status observed", reply: "")
      when "/check MASTER" then check(["MASTER"])
      when "/help"
        Result.new(status: "PASS", reason: "browser commands", reply: "/status, /check MASTER, /help; ordinary text uses the local model.")
      when %r{\A/}
        Result.new(status: "REFUSED", reason: "use the local CLI for this command", reply: "")
      else
        return Result.new(status: "INCONCLUSIVE", reason: NO_MODEL, reply: "") unless @provider

        @browser_conversation ||= new_agent(read_only: true)
        @browser_conversation.run(line, scope: "read-only browser conversation")
      end
    end

    private

    # A scan that measured no file has not passed; it is inconclusive.
    def check_status(scan)
      return "FAIL" if scan.findings.any?
      return "PASS" if scan.files.size > scan.skipped.size

      "INCONCLUSIVE"
    end

    # /check with no argument scopes the core paths /fix would, or the whole tree.
    def core_roots
      present = Fix.core_paths(@root)
      present.empty? ? ["."] : present
    end

    def show(text)
      @io.print(text)
      0
    end

    def repl
      status
      Log.out("master", "interactive session; /help lists commands, /quit leaves", io: @io)
      while (line = prompt_line)
        break if %w[/quit /exit].include?(line)

        run_command(line)
      end
      0
    end

    # A slash command runs its argv form; dispatch owns that table. /quit and
    # /tts exist only here, so the repl handles them itself.
    def run_command(line)
      word, *args = line.split
      return if word.nil?
      return toggle_voice if word == "/tts"
      return converse(line) unless SLASH_COMMANDS.include?(word)

      dispatch([word.delete_prefix("/"), *args])
    end

    def converse(line)
      return Log.out("model", NO_MODEL, io: @io) unless @provider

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

    def new_agent(full_prompt: false, max_steps: Agent::DEFAULT_MAX_STEPS, read_only: false)
      council = Provider.council_from_env(@env) if full_prompt
      Agent.new(provider: @provider, tools: @tools, ledger: @ledger,
                full_prompt: full_prompt, max_steps: max_steps, read_only: read_only, council: council)
    end

    def finish(outcome)
      Log.out("master", "#{outcome.status} #{outcome.reason}", io: @io)
      speak_outcome(outcome) if outcome.reply.to_s.empty?
      EXIT_CODES.fetch(outcome.status)
    end

    def speak_outcome(outcome)
      @voice&.speak("#{outcome.status.downcase}. #{outcome.reason}")
    end

    def toggle_voice
      @voice&.stop
      @voice = @voice ? nil : Voice.from_env(@env.to_h.merge("MASTER_TTS" => "1"))
      Log.out("voice", @voice ? "on: #{@voice.engine}" : "off", io: @io)
    end

    def confirm(cmd)
      return true if @env["MASTER_YES"] == "1"
      return false unless @input.respond_to?(:tty?) && @input.tty?

      $stderr.print("tool0: approve: #{cmd} [y/N] ")
      @input.gets.to_s.strip.match?(/\Ay(es)?\z/i)
    end

    # git absent, or the path outside a work tree: the current directory stands in.
    def project_root
      out, ok = Open3.capture2("git", "rev-parse", "--show-toplevel", err: File::NULL)
      ok.success? ? out.strip : Dir.pwd
    rescue Errno::ENOENT
      Dir.pwd
    end

    def state_dir
      base = @env["XDG_STATE_HOME"] || File.join(Dir.home, ".local", "state")
      File.join(base, "master", "#{File.basename(@root)}-#{Digest::SHA256.hexdigest(@root)[0, 8]}")
    end
  end
end
