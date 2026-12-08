# frozen_string_literal: true

require "tmpdir"
require_relative "process_runner"
require_relative "production_host"
require_relative "voice_shaping"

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
    MAX_SPEECH_BYTES = 16_000

    attr_reader :engine

    # A Voice, or nil when silenced, not interactive, or no engine exists.
    def self.from_env(env = ENV, tty: $stdout.tty?, log: Log)
      return nil if ProductionHost.detected?(env: env)
      return nil if env["MASTER_TTS"] == "0" || (!tty && env["MASTER_TTS"] != "1")

      name = env["MASTER_TTS_ENGINE"] || ENGINES.keys.find { |engine| on_path?(engine, env) }
      if name && ENGINES.key?(name) && on_path?(name, env)
        return new(name, language: env.fetch("MASTER_TTS_LANG", "en"), native_voice: env["MASTER_SAY_VOICE"])
      end

      log.out("voice", "off: no speech engine found (#{ENGINES.keys.join(', ')})")
      nil
    end

    # Batch recognition is local and explicitly requested. The recording and
    # transcript stay in a private temporary directory and are removed on exit.
    def self.transcribe(env: ENV, io: $stdout, runner: ProcessRunner)
      return nil if ProductionHost.detected?(env: env)

      recorder, binary, model = transcribe_tools(env)
      unless recorder && binary && model
        Log.out("voice", "INCONCLUSIVE: local SoX rec, whisper.cpp and model required", io: io)
        return nil
      end

      Dir.mktmpdir("master-voice-") do |dir|
        audio = record_speech(recorder, dir, io, runner)
        return nil unless audio

        transcribe_audio(binary, model, audio, dir, io, runner)
      end
    rescue SystemCallError, IOError
      Log.out("voice", "INCONCLUSIVE: local speech recognition unavailable", io: io)
      nil
    end

    # Local SoX recorder, whisper.cpp binary and a readable model file.
    def self.transcribe_tools(env)
      recorder = "rec" if on_path?("rec", env)
      binary = %w[whisper-cli whisper-cpp].find { |name| on_path?(name, env) }
      model = env["MASTER_WHISPER_MODEL"] || File.join(Dir.home, ".local/share/master/ggml-base.en.bin")
      model = nil unless File.file?(model) && File.readable?(model)
      [recorder, binary, model]
    end

    # Eight seconds of mono 16 kHz from the local microphone.
    def self.record_speech(recorder, dir, io, runner)
      audio = File.join(dir, "speech.wav")
      Log.out("voice", "listening for eight seconds; local microphone only", io: io)
      _, code = runner.capture([recorder, "-q", "-r", "16000", "-c", "1", "-b", "16", audio,
                                "trim", "0", "8"], cwd: dir, timeout: 12)
      return audio if code.zero? && File.file?(audio)

      Log.out("voice", "INCONCLUSIVE: local recording failed", io: io)
      nil
    end

    def self.transcribe_audio(binary, model, audio, dir, io, runner)
      output = File.join(dir, "transcript")
      _, code = runner.capture([binary, "-m", File.expand_path(model), "-f", audio, "-l", "en",
                                "-nt", "-otxt", "-of", output], cwd: dir, timeout: 90)
      transcript = File.read("#{output}.txt", encoding: "UTF-8").strip if code.zero? && File.file?("#{output}.txt")
      return transcript if transcript && transcript.valid_encoding? && !transcript.empty?

      Log.out("voice", "INCONCLUSIVE: no complete local transcript", io: io)
      nil
    end

    def self.on_path?(command, env)
      env.fetch("PATH", "").split(File::PATH_SEPARATOR).any? { |dir| File.executable?(File.join(dir, command)) }
    end

    def initialize(engine, language: "en", native_voice: nil, spawner: ->(argv) { Process.spawn(*argv, %i[out err] => File::NULL) })
      @engine = engine
      @language = language == "nb" ? "nb" : "en"
      @native_voice = native_voice
      @spawner = spawner
      @pid = nil
    end

    def speak(text)
      words = spoken(text)
      return if words.empty?

      stop
      if words.bytesize > MAX_SPEECH_BYTES
        Log.out("voice", "INCONCLUSIVE: speech exceeds #{MAX_SPEECH_BYTES} bytes; transcript preserved")
        return
      end
      @pid = @spawner.call(speech_argv(words))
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

    def speech_argv(words)
      case @engine
      when "espeak-ng", "espeak" then [@engine, "-v", @language, "--", words]
      when "say"
        @native_voice.to_s.empty? ? ["say", words] : ["say", "-v", @native_voice, "--", words]
      else ENGINES.fetch(@engine).call(words)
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
      Shaping.technical_prose(prose, @language)
    end
  end
end
