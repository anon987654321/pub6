# frozen_string_literal: true

require "tmpdir"
require "json"
require_relative "process_runner"
require_relative "production_host"
require_relative "voice_shaping"

module Master
  # Speech for the CLI. On by default on desktop terminals. Speaks prose
  # only and never blocks: a new utterance stops the previous one.
  # MASTER_TTS=0 silences it; MASTER_TTS=1 forces it on; MASTER_TTS_ENGINE picks one.
  class Voice
    MASTER = File.expand_path("../../bin/master", __dir__)
    ENGINES = %w[edge-tts termux-tts-speak say espeak-ng espeak spd-say].freeze
    MAX_SPEECH_BYTES = 16_000

    attr_reader :engine

    # A Voice, or nil when silenced, not interactive, or no engine exists.
    def self.from_env(env = ENV, tty: $stdout.tty?, log: Log)
      return nil if ProductionHost.detected?(env: env)
      return nil if env["MASTER_TTS"] == "0" || (!tty && env["MASTER_TTS"] != "1")

      mobile = termux?(env)
      return nil if mobile && env["MASTER_TTS"] != "1"

      engines = mobile ? ENGINES - ["edge-tts"] : ENGINES
      name = env["MASTER_TTS_ENGINE"] || engines.find { |engine| usable?(engine, env) }
      if name && ENGINES.include?(name) && usable?(name, env)
        return new(name, language: env.fetch("MASTER_TTS_LANG", "en"), native_voice: env["MASTER_SAY_VOICE"])
      end

      log.out("voice", "off: no speech engine found (#{ENGINES.join(', ')})")
      nil
    end

    # Batch recognition is local and explicitly requested. The recording and
    # transcript stay in a private temporary directory and are removed on exit.
    def self.transcribe(env: ENV, io: $stdout, runner: ProcessRunner)
      return nil if ProductionHost.detected?(env: env)

      tools = transcription_tools(env, io)
      return nil unless tools

      Dir.mktmpdir("master-voice-") do |dir|
        audio = record_speech(dir, tools.first, io, runner)
        return nil unless audio

        binary, model = tools.drop(1)
        transcript = transcribe_audio(dir, audio, binary, model, runner)
        next transcript if transcript

        Log.out("voice", "INCONCLUSIVE: no complete local transcript", io: io)
        nil
      end
    rescue SystemCallError, IOError
      Log.out("voice", "INCONCLUSIVE: local speech recognition unavailable", io: io)
      nil
    end

    def self.transcription_tools(env, io)
      recorder = recording_backend(env)
      binary = %w[whisper-cli whisper-cpp].find { |name| on_path?(name, env) }
      model = whisper_model(env)
      return [recorder, binary, model] if recorder && binary && model && File.file?(model) && File.readable?(model)

      Log.out("voice", "INCONCLUSIVE: local recorder (SoX or Termux:API with ffmpeg), whisper.cpp and model required", io: io)
      nil
    end

    def self.termux?(env)
      !env["TERMUX_VERSION"].to_s.empty? || env["PREFIX"].to_s.start_with?("/data/data/com.termux/")
    end

    def self.recording_backend(env)
      return "termux-microphone-record" if termux?(env) && %w[termux-microphone-record ffmpeg].all? { |tool| on_path?(tool, env) }
      "rec" if on_path?("rec", env)
    end

    def self.record_speech(dir, recorder, io, runner)
      return record_termux(dir, io, runner) if recorder == "termux-microphone-record"

      audio = File.join(dir, "speech.wav")
      Log.out("voice", "listening for eight seconds; local microphone only", io: io)
      _, code = runner.capture([recorder, "-q", "-r", "16000", "-c", "1", "-b", "16", audio,
                                "trim", "0", "8"], cwd: dir, timeout: 12)
      return audio if code.zero? && File.file?(audio)

      Log.out("voice", "INCONCLUSIVE: local recording failed", io: io)
      nil
    end

    # Android records AAC with a finite native limit. Convert locally for Whisper.
    # On interruption stop only a recording that belongs to this invocation.
    def self.record_termux(dir, io, runner, wait: -> { sleep 8.5 })
      source = File.join(dir, "speech.m4a")
      audio = File.join(dir, "speech.wav")
      Log.out("voice", "listening for eight seconds; local Android microphone only", io: io)
      output, code = runner.capture(["termux-microphone-record", "-f", source, "-l", "8", "-e", "aac", "-r", "16000", "-c", "1"], cwd: dir, timeout: 10)
      unless code.zero? && output.include?("Recording started: #{source}")
        Log.out("voice", "INCONCLUSIVE: Android recording did not start", io: io)
        return
      end

      started = true
      wait.call
      stop_termux_recording(dir, source, runner)
      started = false
      return unless File.file?(source) && File.size?(source)

      _, code = runner.capture(["ffmpeg", "-nostdin", "-v", "error", "-i", source, "-ar", "16000", "-ac", "1", "-c:a", "pcm_s16le", audio], cwd: dir, timeout: 15)
      return audio if code.zero? && File.size?(audio)

      Log.out("voice", "INCONCLUSIVE: Android recording conversion failed", io: io)
      nil
    ensure
      stop_termux_recording(dir, source, runner) if started
    end

    def self.stop_termux_recording(dir, source, runner)
      output, code = runner.capture(["termux-microphone-record", "-i"], cwd: dir, timeout: 5)
      info = JSON.parse(output) if code.zero?
      if info.is_a?(Hash) && info["isRecording"] && info["outputFile"] == source
        runner.capture(["termux-microphone-record", "-q"], cwd: dir, timeout: 5)
      end
    rescue JSON::ParserError, SystemCallError, IOError
      # The native eight-second limit remains in force.
      nil
    end

    def self.transcribe_audio(dir, audio, binary, model, runner)
      output = File.join(dir, "transcript")
      _, code = runner.capture([binary, "-m", File.expand_path(model), "-f", audio, "-l", whisper_language(model),
                                "-nt", "-otxt", "-of", output], cwd: dir, timeout: 90)
      transcript = File.read("#{output}.txt", encoding: "UTF-8").strip if code.zero? && File.file?("#{output}.txt")
      transcript if transcript && transcript.valid_encoding? && !transcript.empty?
    end

    # Lightest installed whisper.cpp model first; the operator's choice wins.
    WHISPER_MODELS = %w[ggml-base.en.bin ggml-base.bin ggml-small.en.bin ggml-small.bin].freeze

    def self.whisper_model(env)
      return env["MASTER_WHISPER_MODEL"] if env["MASTER_WHISPER_MODEL"]

      home = env["HOME"] || Dir.home
      dirs = %w[.local/share/master .local/share/whisper].map { |dir| File.join(home, dir) }
      WHISPER_MODELS.product(dirs).map { |name, dir| File.join(dir, name) }.find { |path| File.file?(path) }
    end

    # Boot transcript: what /listen will use, or nil; reads nothing aloud.
    def self.microphone(env)
      binary = %w[whisper-cli whisper-cpp].find { |name| on_path?(name, env) }
      model = whisper_model(env)
      "#{binary} #{File.basename(model, '.bin').delete_prefix('ggml-')}, /listen" if recording_backend(env) && binary && model && File.file?(model)
    end

    # An English-only model is told so; a multilingual one hears Norwegian too.
    def self.whisper_language(model) = File.basename(model).include?(".en.") ? "en" : "auto"

    def self.on_path?(command, env)
      env.fetch("PATH", "").split(File::PATH_SEPARATOR).any? { |dir| File.executable?(File.join(dir, command)) }
    end

    # Edge renders through ffmpeg's house chain and needs a local player.
    def self.usable?(engine, env)
      return on_path?(engine, env) unless engine == "edge-tts"

      %w[edge-tts ffmpeg].all? { |tool| on_path?(tool, env) } && %w[afplay ffplay].any? { |tool| on_path?(tool, env) }
    end

    def initialize(engine, language: "en", native_voice: nil,
                   spawner: ->(argv) { Process.spawn(*argv, %i[out err] => File::NULL, pgroup: true) })
      @engine = engine
      @language = language == "nb" ? "nb" : "en"
      @native_voice = native_voice
      @spawner = spawner
      @playback = Mutex.new
    end

    # Each reply is spoken in its own language: Norwegian by Pernille,
    # English by Christopher, whatever language the session started in.
    def speak(text)
      language = self.class.language_of(text, fallback: @language)
      words = self.class.spoken(text, language: language)
      return if words.empty?

      if words.bytesize > MAX_SPEECH_BYTES
        Log.out("voice", "INCONCLUSIVE: speech exceeds #{MAX_SPEECH_BYTES} bytes; transcript preserved")
        return
      end
      @playback.synchronize do
        next unless stop_player

        pid = @spawner.call(speech_argv(words, language))
        @player = Process.detach(pid) if pid.is_a?(Integer)
      end
    end

    def stop
      @playback.synchronize { stop_player }
    end

    def stop_player
      return true unless @player&.alive?

      # A slow player must exit before the next utterance starts.
      Process.kill("TERM", -@player.pid)
      return true if @player.join(0.25)

      Process.kill("KILL", -@player.pid)
      return true if @player.join(1)

      Log.out("voice", "INCONCLUSIVE: previous player still running")
      false
    rescue Errno::ESRCH
      !@player.join(1).nil?
    end
    private :stop_player

    # Prose may open with a dash; -- keeps it from being read as an option.
    def speech_argv(words, language = @language)
      case @engine
      when "espeak-ng", "espeak" then [@engine, "-v", language, "--", words]
      when "edge-tts" then [RbConfig.ruby, MASTER, "voice", "say", language, "--", words]
      when "termux-tts-speak" then [@engine, "-l", language, "--", words]
      when "say"
        ["say", *(["-v", @native_voice] unless @native_voice.to_s.empty?), "--", words]
      when "spd-say" then [@engine, "--wait", "--", words]
      end
    end

    # macOS say needs an installed English voice per persona; other engines pick their own.
    def self.say_voices(engine, runner, cwd)
      return [[], nil] unless engine == "say"

      available, code = runner.capture(["say", "-v", "?"], cwd: cwd, timeout: 15)
      return [[], "local voice enumeration failed (#{code})"] unless code.zero?

      voices = available.lines.filter_map { |line| line[/\A(.+?)\s+en_[A-Z]{2}\s+#/, 1]&.strip }.uniq
      voices.empty? ? [[], "no installed English council voice"] : [voices, nil]
    end

    # Replay recorded council utterances in sequence. Never send the private
    # journal to a remote speech service. Local voice availability varies.
    def self.play_council(events, profiles:, env:, cwd:, runner: ProcessRunner)
      return "speech disabled" if env["MASTER_TTS"] == "0"
      engines = %w[say espeak-ng espeak]
      preferred = env["MASTER_TTS_ENGINE"]
      engines.unshift(engines.delete(preferred)) if engines.include?(preferred)
      engine = engines.find { |candidate| on_path?(candidate, env) }
      return "no local council speech engine" unless engine

      voices, failure = say_voices(engine, runner, cwd)
      return failure if failure
      events.each do |event|
        name = event[:specialist].to_s
        next if name.empty?

        content = event.fetch(:content)
        words = content.is_a?(String) ? content : JSON.generate(content)
        words = "#{name}. #{words}".gsub(/\s+/, " ").strip
        return "utterance too large or invalid; transcript preserved" if words.bytesize > MAX_SPEECH_BYTES || words.include?("\0")

        index = profiles.keys.index(name) || profiles.size
        profile = profiles.fetch(name, {})
        argv = council_argv(engine, words, profile, index, voices)
        _, code = runner.capture(argv, cwd: cwd, timeout: 120)
        return "local speech failed for #{name} (#{code}); transcript preserved" unless code.zero?
      end
      nil
    end

    def self.council_argv(engine, words, profile, index, voices)
      rate = (175 * (1 + profile.fetch("rate", "0").to_i / 100.0)).round.clamp(100, 260)
      pitch = (50 + profile.fetch("pitch", "0").to_i * 2).clamp(0, 99)
      if engine == "say"
        ["say", "-v", voices.fetch(index % voices.size), "-r", rate.to_s, "--", words]
      else
        variants = %w[m1 f1 m2 f2 m3 f3 m4 f4 m5 f5 m6 m7]
        [engine, "-v", "en-us+#{variants.fetch(index % variants.size)}",
         "-s", rate.to_s, "-p", pitch.to_s, "--", words]
      end
    end

    # The browser and native speech engines share one prose transformation.
    # Shaping alone does not synthesize, play or transmit any audio.
    def self.spoken(text, language: "en")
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
      Shaping.technical_prose(Shaping.concise(prose, language), language)
    end

    def spoken(text) = self.class.spoken(text, language: @language)

    NORWEGIAN_WORDS = %w[jeg ikke og det er du deg meg hva hvordan hvorfor når på til med som har kan vil
                         skal bruker snakker takk hei klart dette denne også eller men fra].freeze
    ENGLISH_WORDS = %w[the and is are you to of it what how why when with that this can will have for].freeze

    # Common function words and words spelt with æ, ø or å vote; a tie keeps
    # the session's language, so a Norwegian name alone never switches voice.
    def self.language_of(text, fallback: "en")
      prose = text.to_s.gsub(/```.*?```/m, " ").gsub(/`[^`]*`/, " ")
      words = prose.downcase.scan(/\p{L}+/)
      nb = words.count { |word| NORWEGIAN_WORDS.include?(word) || word.match?(/[æøå]/) }
      en = words.count { |word| ENGLISH_WORDS.include?(word) }
      return fallback if nb == en

      nb > en ? "nb" : "en"
    end
  end
end
