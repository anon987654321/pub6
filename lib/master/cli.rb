# frozen_string_literal: true

require "digest"
require "open3"

module Master
  # Command surface: one interactive session and four commands.
  class CLI
    HELP = <<~HELP
      usage: master [command] [paths]
        (none)   interactive session; also /fix, /check, /status, /prompt, /tts, /quit
        fix      repair paths, else uncommitted changes, else constitutional core
        check    run the detectors only; no model, no changes
        prompt   print the constitution to paste into any model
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
      when "prompt" then show(Constitution.load.text)
      when "status" then show(nil) { status }
      when "help", "-h", "--help" then show(HELP)
      else
        Log.out("master", "unknown command #{command}; see master help")
        1
      end
    end

    def fix(paths)
      agent = @provider && -> { new_agent }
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
      Log.out("master", "constitution #{c.version} sha #{c.digest}, #{c.principle_names.size} principles", io: @io)
      Log.out("master", "model #{model}", io: @io)
      Log.out("master", "voice #{@voice ? @voice.engine : 