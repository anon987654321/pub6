# frozen_string_literal: true

require "digest"
require "open3"

module Master
  class CLI
    HELP = <<~HELP
      usage: master [command] [paths]
        (none)   interactive session; also /fix, /check, /status, /prompt, /tts, /quit
        fix      exhaustive repair of every file in scope until plateau
        check    run the detectors only; no model, no changes
        prompt   print constitution (add --full for law corpus)
        status   show constitution, model, voice and detector state
      MASTER_MODEL=provider:model chooses the model (#{Provider::PRESETS.keys.join(', ')})
      MASTER_YES=1 approves non-destructive commands without asking
      MASTER_TTS=0 silences speech, which is on by default in a terminal
    HELP

    def self.start(argv) = new.dispatch(argv)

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
      command, *paths = argv
      case command
      when nil then repl
      when "fix" then finish(fix(paths))
      when "check" then finish(check(paths))
      when "prompt" then show_prompt(paths)
      when "status" then show(nil) { status }
      when "help", "-h", "--help" then show(HELP)
      else
        Log.out("master", "unknown command #{command}; see master help")
        1
      end
    end

    def fix(paths)
      agent = @provider && -> { new_agent(full_prompt: true, max_steps: Agent::FIX_MAX_STEPS) }
      Fix.new(root: @root, tools: @tools, ledger: @ledger, agent: agent).run(paths)
    end

    def check(paths)
      roots = if paths.empty?
                present = Fix::CORE_PATHS.select { |p| File.exist?(File.join(@root, p)) }
                present.empty? ? ["."] : present
              else
                paths
              end
      scan = Scan.new(Scan.files(@root, roots), root: @root).run
      scan.findings.each { |f| Log.finding(f, io: @io) }
      scan.skipped.values.tally.each do |reason, n|
        Log.out("law", "skipped #{n} files: #{reason}", io: @io)
      end
      summary = "#{scan.findings.size} findings in #{scan.files.size} files"
      Result.new(status: scan.findings.empty? ? "PASS" : "FAIL", reason: summary, reply: "")
    end

    def status
      c = Constitution.load
      model = @provider ? @provider.label : "none; set MASTER_MODEL=provider:model"
      voice = @voice ? @voice.engine : "off"
      Log.out("master", "constitution #{c.version} sha #{c.digest}, #{c.principle_names.size} principles", io: @io)
      Log.out("master", "model #{model}", io: @io)
      Log.out("master", "voice #{voice}", io: @io)
      Log.out("master", "#{Law.all.size} detectors; root #{@root}; receipts #{state_dir}", io: @io)
    end

    private

    def show_prompt(paths)
      full = paths.include?("--full")
      @io.print(Constitution.load.system_prompt(full: full))
      0
    end

    def repl
      status
      agent = nil
      while (line = prompt_line)
        case line
        when "" then next
        when "/quit", "/exit" then break
        when %r{\A/fix\b} then finish(fix(line.split.drop(1)))
        when %r{\A/check\b} then finish(check(line.split.drop(1)))
        when "/status" then status
        when "/prompt" then @io.print(Constitution.load.system_prompt(full: false))
        when %r{\A/prompt\s+--full\b} then @io.print(Constitution.load.system_prompt(full: true))
        when "/tts" then toggle_voice
        when "/help" then @io.print(HELP)
        else
          next Log.out("model", "none configured; set MASTER_MODEL=provider:model") unless @provider

          agent ||= new_agent
          outcome = agent.run(line, scope: @root)
          @io.puts(outcome.reply)
          @voice&.speak(outcome.reply)
          finish(outcome)
        end
      end
      0
    end

    def prompt_line
      @io.print("master> ")
      @input.gets&.strip
    end

    def show(text)
      text ? @io.print(text) : yield
      0
    end

    def new_agent(full_prompt: false, max_steps: Agent::DEFAULT_MAX_STEPS)
      Agent.new(provider: @provider, tools: @tools, ledger: @ledger,
                full_prompt: full_prompt, max_steps: max_steps)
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
