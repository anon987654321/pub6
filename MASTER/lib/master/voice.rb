# frozen_string_literal: true

require "tmpdir"
require_relative "process_runner"
require_relative "production_host"

module Master
  # Speech for the CLI. On by default in an interactive terminal. Speaks prose
  # only and never blocks: a new utterance stops the previous one.
  # MASTER_TTS=0 silences it; MASTER_TTS=1 forces it on; MASTER_TTS_ENGINE picks one.
  class Voice
    ENGINES = {
      "termux-tts-speak" => ->(text) { ["termux-tts-speak", text] },
      "say" => ->(text) { ["say", text] },
      "espeak-ng" => ->(text) { ["espeak-ng", "-v", "nb", text] },
      "espeak" => ->(text) { ["espeak", text] },
      "spd-say" => ->(text) { ["spd-say", "--wait", text] }
    }.freeze
    MAX_CHARS = 1_500

    attr_reader :engine

    # A Voice, or nil when silenced, not interactive, or no engine exists.
    def self.from_env(env = ENV, tty: $stdout.tty?, log: Log)
      return nil if env["MASTER_TTS"] == "0" || (!tty && env["MASTER_TTS"] != "1")

      name = env["MASTER_TTS_ENGINE"] || ENGINES.keys.find { |engine| on_path?(engine, env) }
      return new(name) if name && ENGINES.key?(name)

      log.out("voice", "off: no speech engine found (#{ENGINES.keys.join(', ')})")
      nil
    end

    # Batch recognition is local and explicitly requested. The recording and
    # transcript stay in a private temporary directory and are removed on exit.
    def self.transcribe(env: ENV, io: $stdout, runner: ProcessRunner)
      return nil if ProductionHost.detected?(env: env)

      recorder = "rec" if on_path?("rec", env)
      binary = %w[whisper-cli whisper-cpp].find { |name| on_path?(name, env) }
      model = env["MASTER_WHISPER_MODEL"] || File.join(Dir.home, ".local/share/master/ggml-base.en.bin")
      unless recorder && binary && File.file?(model) && File.readable?(model)
        Log.out("voice", "INCONCLUSIVE: local SoX rec, whisper.cpp and model required", io: io)
        return nil
      end

      Dir.mktmpdir("master-voice-") do |dir|
        audio = File.join(dir, "speech.wav")
        output = File.join(dir, "transcript")
        Log.out("voice", "listening for eight seconds; local microphone only", io: io)
        _, code = runner.capture([recorder, "-q", "-r", "16000", "-c", "1", "-b", "16", audio,
                                  "trim", "0", "8"], cwd: dir, timeout: 12)
        unless code.zero? && File.file?(audio)
          Log.out("voice", "INCONCLUSIVE: local recording failed", io: io)
          return nil
        end

        _, code = runner.capture([binary, "-m", File.expand_path(model), "-f", audio, "-l", "en",
                                  "-nt", "-otxt", "-of", output], cwd: dir, timeout: 90)
        transcript = File.read("#{output}.txt", encoding: "UTF-8").strip if code.zero? && File.file?("#{output}.txt")
        return transcript if transcript && transcript.valid_encoding? && !transcript.empty?

        Log.out("voice", "INCONCLUSIVE: no complete local transcript", io: io)
        nil
      end
    rescue SystemCallError, IOError
      Log.out("voice", "INCONCLUSIVE: local speech recognition unavailable", io: io)
      nil
    end

    def self.on_path?(command, env)
      env.fetch("PATH", "").split(File::PATH_SEPARATOR).any? { |dir| File.executable?(File.join(dir, command)) }
    end

    def initialize(engine, spawner: ->(argv) { Process.spawn(*argv, %i[out err] => File::NULL) })
      @engine = engine
      @spawner = spawner
      @pid = nil
    end

    def speak(text)
      words = spoken(text)
      return if words.empty?

      stop
      @pid = @spawner.call(ENGINES.fetch(@engine).call(words))
      Process.detach(@pid) if @pid.is_a?(Integer)
    end

    def stop
      return unless @pid.is_a?(Integer)

      begin
        Process.kill("TERM", @pid)
      rescue Errno::ESRCH
        # already finished speaking
      ensure
        @pid = nil
      end
    end

    # Prose a listener can follow: no code, links, markup, or status line.
    def spoken(text)
      prose = text.to_s
                 .gsub(/```.*?```/m, " ")
                 .gsub(/`[^`]*`/, " ")
                 .gsub(/^\s*status:.*$/i, " ")
                 .gsub(%r{https?://\S+}, " ")
                 .delete("*_")
                 .gsub(/[#>|\[\]]/, " ")
                 .gsub(/\s+/, " ")
                 .gsub(/\s+([,.;:!?])/, "\\1")
                 .strip
      return prose if prose.size <= MAX_CHARS

      "#{prose[0, MAX_CHARS].sub(/\s\S*\z/, "")}."
    end
  end
end
