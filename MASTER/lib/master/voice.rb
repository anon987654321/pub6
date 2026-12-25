# frozen_string_literal: true

require "tmpdir"
require "json"
require "digest"
require "yaml"
require_relative "execution"
require_relative "execution"

module Master

  class Voice
    # Speech-only respelling. Never changes the transcript.
    module Shaping
      Line = Struct.new(:text, :rate, :pitch)

      # Strunk and White for the ear: drop flattery, filler and wordy phrasing.
      # Preserve limits, negation, modality and intensity (only, just, very).
      CONCISE = {
        "en" => [
          [/\A(?:certainly|of course|absolutely|great question|sure thing|good question)[!,.]\s*/i, ""],
          [/\b(?:in summary|notably|importantly|it is worth noting that|it's worth noting that|needless to say),?\s*/i, ""],
          [/\b(?:basically|(?<!not )(?<!n't )(?<!n’t )really)\s+/i, ""],
          [/\bin order to\b/i, "to"], [/\bdue to the fact that\b/i, "because"],
          [/\bat this point in time\b/i, "now"], [/\ba number of\b/i, "several"],
          [/,?\s*(?:as a result|for this reason|accordingly|in effect)\./i, "."],
        ],
        "nb" => [
          [/\b(?:liksom)\s+/i, ""],
          [/\bfor å kunne\b/i, "for å"],
        ],
      }.freeze

      # Performance is seeded by the words, so the same reply always sounds the
      # same. Grave news drops the act: no laughter over a failure or a loss.
      GRAVE = /\b(?:fail\w*|refus\w*|inconclusive|error\w*|broken|danger\w*|security|secret\w*|password\w*|
                  money|payment\w*|health|death|died|grief|irreversible|outage|lost|harm\w*)\b/xi
      CONTRAST = /\A(?:but|however|sadly|unfortunately|honestly|still|men|dessverre|likevel)\b/i
      INTERJECTIONS = {
        "en" => { laugh: ["Haha!", "Hah!", "Ha, ha!"], sigh: ["Hmm.", "Ahh,", "Oh."] },
        "nb" => { laugh: ["Haha!", "Ha!"], sigh: ["Hmm.", "Åh."] },
      }.freeze
      LAUGH_CHANCE = 0.25
      SIGH_CHANCE = 0.12
      PHRASE_CHARS = 240

      module_function

      def concise(prose, language)
        CONCISE.fetch(language == "nb" ? "nb" : "en").reduce(prose) { |text, (pattern, plain)| text.gsub(pattern, plain) }
               .gsub(/\s+([,.;:!?])/, "\\1")
      end

      # Neural voices sound most human over whole phrases, so sentences of one
      # kind share a request. Each phrase gets a gentle contour; large pitch
      # shifts make a neural voice sound synthetic.
      def performance(prose, language)
        key = language == "nb" ? "nb" : "en"
        sentences = prose.scan(/[^.!?]+[.!?]*/).map(&:strip).reject(&:empty?)
        return phrases(sentences).map { |phrase, _| Line.new(phrase, -3, -2) } if prose.match?(GRAVE)

        random = Random.new(Digest::SHA256.hexdigest(prose).to_i(16))
        cues = INTERJECTIONS.fetch(key)
        phrases(sentences).each_with_index.flat_map do |(phrase, kind), index|
          lines = []
          lines << Line.new(cues[:sigh].sample(random: random), -10, -4) if kind == :aside || (index.positive? && random.rand < SIGH_CHANCE)
          lines << Line.new(phrase, *contour(kind, random))
          # Laughter is switched off by operator request (2026-12-21): never speak "ha".
          lines
        end
      end

      def phrases(sentences)
        sentences.each_with_object([]) do |sentence, out|
          kind = kind_of(sentence)
          if out.any? && out.last[1] == kind && kind == :plain && out.last[0].length + sentence.length < PHRASE_CHARS
            out.last[0] = "#{out.last[0]} #{sentence}"
          else
            out << [+sentence, kind]
          end
        end
      end

      def kind_of(sentence)
        if sentence.end_with?("?") then :question
        elsif sentence.end_with?("!") then :exclaim
        elsif sentence.start_with?("(") || sentence.match?(CONTRAST) then :aside
        else :plain
        end
      end

      def contour(kind, random)
        case kind
        when :question then [2, 5]
        when :exclaim then [7, 4]
        when :aside then [-6, -4]
        else [random.rand(-4..4), random.rand(-2..2)]
        end
      end

      COUNT_RE = %r{(?<![\w/.])(\d+)/(\d+)(?![\w/]|\.\d)}
      VERSION_RE = /\b(v)?(\d+(?:\.\d+){2,})\b/
      DATE_DOTTED = /\A\d{1,2}\.\d{1,2}\.\d{4}\z/

      WORDS = {
        "en" => { dot: "dot", point: "point", of: "of", version: "version", commit: "a commit" },
        "nb" => { dot: "punkt", point: "komma", of: "av", version: "versjon", commit: "en commit" },
      }.freeze

      UNITS = {
        "en" => { "ms" => %w[millisecond milliseconds], "s" => %w[second seconds],
                  "KB" => %w[kilobyte kilobytes], "MB" => %w[megabyte megabytes],
                  "GB" => %w[gigabyte gigabytes], "TB" => %w[terabyte terabytes],
                  "KiB" => %w[kibibyte kibibytes], "MiB" => %w[mebibyte mebibytes],
                  "GiB" => %w[gibibyte gibibytes], "TiB" => %w[tebibyte tebibytes],
                  "Hz" => %w[hertz hertz], "kHz" => %w[kilohertz kilohertz],
                  "dB" => %w[decibel decibels], "px" => %w[pixel pixels], "%" => %w[percent percent] },
        "nb" => { "ms" => %w[millisekund millisekunder], "s" => %w[sekund sekunder],
                  "KB" => %w[kilobyte kilobyte], "MB" => %w[megabyte megabyte],
                  "GB" => %w[gigabyte gigabyte], "TB" => %w[terabyte terabyte],
                  "KiB" => %w[kibibyte kibibyte], "MiB" => %w[mebibyte mebibyte],
                  "GiB" => %w[gibibyte gibibyte], "TiB" => %w[tebibyte tebibyte],
                  "Hz" => %w[hertz hertz], "kHz" => %w[kilohertz kilohertz],
                  "dB" => %w[desibel desibel], "px" => %w[piksel piksler], "%" => %w[prosent prosent] },
      }.freeze
      UNIT_RE = /(?<![\w.])(\d+(?:[.,]\d+)?)\s?(ms|kHz|Hz|KiB|MiB|GiB|TiB|KB|MB|GB|TB|dB|px|s|%)(?![A-Za-z])/

      ABBREVIATIONS = {
        "en" => { /\be\.g\./i => "for example", /\bi\.e\./i => "that is", /\bvs\./i => "versus",
                  /\bapprox\./i => "approximately", /\betc\./i => "et cetera" },
        "nb" => { /\bf\.eks\./i => "for eksempel", /\bbl\.a\./i => "blant annet", /\bdvs\./i => "det vil si",
                  /\bosv\./i => "og så videre", /\bca\./i => "cirka", /\bmht\./i => "med hensyn til" },
      }.freeze
      TRAILING_ABBREVIATIONS = ["et cetera", "og så videre"].freeze

      def technical_prose(text, language)
        key = language == "nb" ? "nb" : "en"
        abbreviations(units(counts(versions(text, key), key), key), key)
      end

      def versions(text, key)
        words = WORDS.fetch(key)
        text.gsub(VERSION_RE) do |match|
          number = Regexp.last_match(2)
          next match if number.match?(DATE_DOTTED)

          spoken = number.split(".").join(" #{words[:point]} ")
          prefix = Regexp.last_match(1)
          named = Regexp.last_match.pre_match.match?(/\b#{Regexp.escape(words[:version])}\s+\z/i)
          prefix && !named ? "#{words[:version]} #{spoken}" : spoken
        end
      end

      # "12/12" in a test report is twelve of twelve, never the twelfth of
      # December. Only a bare pair of whole numbers qualifies; a year or a
      # longer chain is a date and belongs to the engine.
      def counts(text, key)
        text.gsub(COUNT_RE) { "#{Regexp.last_match(1)} #{WORDS.fetch(key)[:of]} #{Regexp.last_match(2)}" }
      end

      def units(text, key)
        table = UNITS.fetch(key)
        text.gsub(UNIT_RE) do
          number = Regexp.last_match(1)
          singular, plural = table.fetch(Regexp.last_match(2))
          "#{number} #{number == '1' ? singular : plural}"
        end
      end

      def abbreviations(text, key)
        ABBREVIATIONS.fetch(key).reduce(text) do |memo, (pattern, spoken)|
          memo.gsub(pattern) do
            tail = Regexp.last_match.post_match
            TRAILING_ABBREVIATIONS.include?(spoken) && tail.match?(/\A\s*(\z|[A-ZÆØÅ])/) ? "#{spoken}." : spoken
          end
        end
      end
    end

    # Browser voice character presets loaded from data/operator.yml.
    # Returns the preset hash for a character name, or nil when absent.
    def self.browser_voice(character)
      path = File.expand_path("../../data/operator.yml", __dir__)
      data = YAML.safe_load_file(path)
      presets = data.fetch("voice_sound").fetch("boot_sound", {}).fetch("browser_voices", {})
      presets[character.to_s]
    end

    # Apply a browser voice preset's rate/pitch to a shaped line.
    def self.apply_browser_voice(line, character)
      preset = browser_voice(character)
      return line unless preset

      rate = line.rate + (preset["rate"] || 0)
      pitch = line.pitch + (preset["pitch"] || 0)
      Shaping::Line.new(line.text, rate, pitch)
    end

    # The face's voice payload: the browser-buildable subset of every
    # character preset plus the room spec. The terminal keeps its engine's
    # units (rate %, pitch Hz, ffmpeg chains); the face keeps multipliers
    # and oscillators. One declared character, two expressible lanes.
    def self.browser_payload
      data = YAML.safe_load_file(File.expand_path("../../data/operator.yml", __dir__))
      sound = data.fetch("voice_sound").fetch("boot_sound")
      characters = sound.fetch("browser_voices", {}).transform_values do |preset|
        preset.fetch("utterance").slice("rate", "pitch")
      end
      { "characters" => characters, "room" => sound.fetch("face_room") }
    end

    # Default voice temperature presets loaded from data/operator.yml.
    # Returns the preset hash for a temperature name, or "neutral" when absent.
    def self.voice_preset(temperature)
      path = File.expand_path("../../data/operator.yml", __dir__)
      data = YAML.safe_load_file(path)
      presets = data.fetch("voice_sound").fetch("boot_sound", {}).fetch("voice_presets", {})
      presets[temperature.to_s] || presets["neutral"]
    end

    # Apply a voice temperature preset's rate/pitch to a shaped line.
    def self.apply_voice_preset(line, temperature)
      preset = voice_preset(temperature)
      rate = line.rate + (preset["rate"] || 0)
      pitch = line.pitch + (preset["pitch"] || 0)
      Shaping::Line.new(line.text, rate, pitch)
    end

    # Voice tone filter chains loaded from data/operator.yml. The default
    # ships the doubler and the room; a named tone replaces the pair. Returns
    # the chain for a name, or the default when absent.
    def self.voice_tone(name = nil)
      path = File.expand_path("../../data/operator.yml", __dir__)
      data = YAML.safe_load_file(path)
      tones = data.fetch("voice_sound").fetch("boot_sound", {}).fetch("voice_tones", {})
      tones[name.to_s] || tones["default"]
    end

    # The tone chain for an environment: MASTER_VOICE_TONE selects an alternate,
    # and an unset or unknown name keeps the doubler-and-room default.
    def self.voice_tone_chain(env = ENV)
      voice_tone(env["MASTER_VOICE_TONE"])
    end
  end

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


  class Voice
    module BootSound
      # The startup sound's signal chain after the voices: the pad's lowpass sweep, the room, the tape, the
      # master fades and the fixed-gain normalisation, plus the bit crush and sample-and-hold of the bells.
      # Every stage takes channels of floats and returns new ones, so the render reads as a pipeline.
      module Dsp
        RATE = 22_050
        TAU = Math::PI * 2

        module_function

        def raised_cosine(phase)
          return 0.0 unless phase.positive?
          return 1.0 if phase >= 1

          0.5 - (0.5 * Math.cos(Math::PI * phase))
        end

        # A one-pole lowpass whose cutoff opens exponentially from from_hz to to_hz over sweep_ms, then
        # settles linearly to settle_hz over settle_ms.
        def lowpass_sweep(samples, filter)
          state = 0.0
          samples.each_with_index.map do |sample, i|
            coefficient = 1 - Math.exp(-TAU * cutoff(filter, i.to_f / RATE) / RATE)
            state += coefficient * (sample - state)
          end
        end

        def cutoff(filter, seconds)
          from = filter.fetch("from_hz").to_f
          to = filter.fetch("to_hz").to_f
          sweep = filter.fetch("sweep_ms") / 1000.0
          return from * ((to / from)**(seconds / sweep)) if seconds < sweep

          settled = [(seconds - sweep) * 1000.0 / filter.fetch("settle_ms"), 1.0].min
          to - ((to - filter.fetch("settle_hz")) * settled)
        end

        # A Schroeder room: damped combs in parallel, then allpasses in series. Left and right use different
        # delay lengths, which is where the width comes from.
        def room(stereo, room)
          stereo.zip(%w[left right]).map do |channel, side|
            wet = allpasses(combs(channel, room, delays: room.fetch("combs_#{side}")), room.fetch("allpasses_#{side}"))
            channel.each_with_index.map { |dry, i| (dry * room.fetch("dry")) + (wet[i] * room.fetch("wet")) }
          end
        end

        def combs(channel, room, delays:)
          out = Array.new(channel.size, 0.0)
          delays.each { |delay| comb_into(out, channel, room:, delay:) }
          out.map { |sample| sample / delays.size }
        end

        def comb_into(out, channel, room:, delay:)
          buffer = Array.new(delay, 0.0)
          damping = room.fetch("damping")
          damped = 0.0

          channel.each_with_index do |sample, i|
            delayed = buffer[i % delay]
            damped = (delayed * (1 - damping)) + (damped * damping)
            buffer[i % delay] = sample + (room.fetch("feedback") * damped)
            out[i] += delayed
          end
        end

        def allpasses(channel, delays)
          delays.reduce(channel) do |signal, delay|
            buffer = Array.new(delay, 0.0)

            signal.each_with_index.map do |sample, i|
              out = (-0.5 * sample) + buffer[i % delay]
              buffer[i % delay] = sample + (0.5 * out)
              out
            end
          end
        end

        # Soft saturation and a lowpassed hiss that fades in with the pad. The noise is seeded, so the render
        # stays deterministic.
        def tape(stereo, tape, swell:)
          hiss = hiss_source(tape)
          drive = tape.fetch("drive")

          stereo.map do |channel|
            channel.each_with_index.map do |sample, i|
              (Math.tanh(drive * sample) / drive) + (hiss.call * raised_cosine(i.to_f / RATE / swell))
            end
          end
        end

        # One smoothed noise stream that runs on through both channels, as the hiss always has.
        def hiss_source(tape)
          random = ::Random.new(tape.fetch("seed"))
          smoothing = tape.fetch("hiss_smoothing")
          level = 10**(tape.fetch("hiss_dbfs") / 20.0)
          noise = 0.0
          -> { (noise += smoothing * (((random.rand * 2) - 1) - noise)) * level }
        end

        # A raised-cosine fade over everything at both ends, so not even the room or the hiss starts hard.
        def master(stereo, master)
          frames = stereo.first.size
          fade_in = master.fetch("fade_in_ms") * RATE / 1000.0
          tail = master.fetch("tail_ms") * RATE / 1000.0

          stereo.map do |channel|
            channel.each_with_index.map do |sample, i|
              sample * raised_cosine(i / fade_in) * raised_cosine((frames - i) / tail)
            end
          end
        end

        # One fixed gain from the measured peak, so the render stays deterministic.
        def normalise(stereo, ceiling_dbfs)
          peak = stereo.flatten.map(&:abs).max
          return stereo unless peak.positive?

          gain = (10**(ceiling_dbfs / 20.0)) / peak
          stereo.map { |channel| channel.map { |sample| (sample * gain).clamp(-1.0, 1.0) } }
        end

        # Apply a per-sample expression, replacing each sample with its result.
        # The expression receives the sample as `s` and the index as `i`.
        def aeval(samples, expression)
          samples.each_with_index.map { |s, i| eval_with_guard(expression, s, i) }
        end

        # Evaluate a restricted per-sample expression: numbers, `s`, `i`, the
        # operators + - * / ** and parentheses. Anything outside that grammar
        # returns the original sample. No Ruby is executed.
        def eval_with_guard(expression, s, i)
          Parser.new(expression, s, i).parse
        rescue StandardError, ScriptError
          s
        end

        # Tiny recursive-descent parser for the arithmetic subset above.
        class Parser
          def initialize(expression, s, i)
            @s = s
            @i = i
            tokenise(expression)
            @pos = 0
          end

          def parse
            value = additive
            fail "trailing input" unless at_end?
            value
          end

          private

          def tokenise(text)
            @tokens = []
            scanner = Scanner.new(text)
            while (token = scanner.next)
              @tokens << token
            end
          end

          def peek
            @tokens[@pos]
          end

          def at_end?
            @pos >= @tokens.size
          end

          def take
            token = @tokens[@pos]
            @pos += 1 if token
            token
          end

          def additive
            value = multiplicative
            loop do
              token = peek
              break unless token == "+" || token == "-"
              @pos += 1
              rhs = multiplicative
              value = token == "+" ? value + rhs : value - rhs
            end
            value
          end

          def multiplicative
            value = power
            loop do
              token = peek
              break unless token == "*" || token == "/" || token == "%"
              @pos += 1
              rhs = power
              value = case token
                       when "*" then value * rhs
                       when "/" then value / rhs
                       else value % rhs
                       end
            end
            value
          end

          def power
            value = unary
            if peek == "**"
              @pos += 1
              value = value ** unary
            end
            value
          end

          def unary
            token = peek
            if token == "-"
              @pos += 1
              -unary
            elsif token == "+"
              @pos += 1
              unary
            else
              primary
            end
          end

          def primary
            token = take
            case token
            when nil then fail "unexpected end"
            when "(" then
              value = additive
              fail "unclosed parenthesis" unless take == ")"
              value
            when "s" then @s
            when "i" then @i
            else
              begin
                Float(token)
              rescue ArgumentError
                fail "unknown token #{token.inspect}"
              end
            end
          end
        end

        # Lexer that keeps numbers and operators separate.
        class Scanner
          OPERATORS = %w[** + - * / % ( ) s i].freeze

          def initialize(text)
            @text = text
            @pos = 0
          end

          def next
            skip_whitespace
            return nil if @pos >= @text.size

            char = @text[@pos]
            if digit?(char) || (char == "." && digit?(@text[@pos + 1]))
              start = @pos
              @pos += 1 while @pos < @text.size && (digit?(@text[@pos]) || @text[@pos] == ".")
              @text[start...@pos]
            elsif @text[@pos, 2] == "**"
              @pos += 2
              "**"
            elsif OPERATORS.include?(char)
              @pos += 1
              char
            else
              fail "unexpected character #{char.inspect}"
            end
          end

          private

          def skip_whitespace
            @pos += 1 while @pos < @text.size && @text[@pos] =~ /\s/
          end

          def digit?(char)
            char =~ /\A[0-9]\z/
          end
        end

        # Bit crusher: reduce each sample to `bits` bits of resolution, then
        # hold each output for `rate` samples (sample-and-hold on the same
        # clock). Lower bits and lower rate both add grit.
        def acrusher(samples, bits, rate)
          levels = (2**(bits - 1)).to_f
          held = 0.0
          samples.each_with_index.map do |sample, i|
            if (i % rate).zero?
              q = (sample * levels).round
              q = levels - 1 if q >= levels
              q = -levels + 1 if q <= -levels
              held = q / levels
            end
            held
          end
        end

        # Resample by dropping or duplicating frames. from_rate/to_rate is the
        # playback-speed ratio; 1.0 is unchanged, 2.0 plays twice as fast.
        def asetrate(samples, from_rate, to_rate)
          ratio = from_rate.to_f / to_rate.to_f
          out = []
          i = 0.0
          while i < samples.size
            out << samples[i.round]
            i += ratio
          end
          out
        end

        # Change tempo without changing pitch: resample at `tempo` ratio, so
        # tempo 0.5 stretches (more samples) and tempo 2.0 compresses (fewer
        # samples). Overlap-free, no resynthesis, deterministic.
        def atempo(samples, tempo)
          ratio = tempo.to_f
          out = []
          i = 0.0
          while i < samples.size
            out << samples[i.round]
            i += ratio
          end
          out
        end

        # Frequency modulation: each sample shifts the carrier phase by
        # `index` times the sample value, so the output is a carrier whose
        # instantaneous frequency follows the input. Deterministic and
        # sample-exact; `rate` is the sample rate in Hz.
        def fm_modulate(samples, carrier_hz, index, rate)
          phase = 0.0
          step = TAU * carrier_hz / rate
          samples.each_with_index.map do |sample, i|
            phase += step + index * sample
            Math.sin(phase)
          end
        end

        def crush(sample, bits)
          levels = (2**(bits - 1)).to_f
          (sample * levels).round / levels
        end

        # Sample-and-hold: every `every` samples the value is taken and kept, a lower rate on the same clock.
        def hold(samples, every)
          held = 0.0
          samples.each_with_index.map { |sample, i| (i % every).zero? ? (held = sample) : held }
        end
      end
    end
  end

  class Voice
    # The original Lysbue score and signal chain.
    # Render only on explicit request, off production, with no network or cache.
    module BootSound
      RATE = Dsp::RATE
      TAU = Dsp::TAU
      SCORE = File.expand_path("../../data/operator.yml", __dir__)

      module_function

      def config = YAML.safe_load_file(SCORE).fetch("voice_sound").fetch("boot_sound")

      def surface_settings(settings, surface) = settings.fetch("surfaces").fetch(surface.to_s)

      def render_file(path, surface: :cli, env: ENV)
        raise ArgumentError, "voice rendering prohibited on production" if ProductionHost.detected?(env: env)
        raise ArgumentError, "surface must be cli or web" unless %i[cli web].include?(surface)

        bytes = wav(render(config, surface:))
        File.open(path, File::WRONLY | File::CREAT | File::EXCL, 0o600) { |file| file.write(bytes) }
        bytes.bytesize
      end

      def play(env: ENV, runner: ProcessRunner)
        return false if ProductionHost.detected?(env: env)
        return false if env["MASTER_TTS"] == "0" || env["MASTER_BOOT_SOUND"] == "0"

        player = %w[afplay ffplay].filter_map do |name|
          env.fetch("PATH", "").split(File::PATH_SEPARATOR).filter_map do |dir|
            path = File.expand_path(name, dir)
            path if File.file?(path) && File.executable?(path)
          end.first
        end.first
        return false unless player

        Dir.mktmpdir("master-chime-") do |dir|
          file = File.join(dir, "lysbue.wav")
          render_file(file, env: env)
          argv = File.basename(player) == "afplay" ? [player, file] :
            [player, "-nodisp", "-autoexit", "-loglevel", "error", file]
          _, code = runner.capture(argv, cwd: dir, timeout: 15)
          code.zero?
        end
      end

      # [left, right], scaled so the louder channel peaks at the surface's ceiling_dbfs.
      def render(settings, surface: :cli)
        shape = surface_settings(settings, surface)
        pad = notes_for(settings, shape:, layer: "pad")
        stereo = mix(settings, pad:, bells: notes_for(settings, shape:, layer: "bells"),
                               frames: (shape.fetch("seconds") * RATE).round)

        stereo = Dsp.room(stereo, settings.fetch("room"))
        stereo = Dsp.tape(stereo, settings.fetch("tape"), swell: pad.first.fetch("attack_ms") / 1000.0)
        Dsp.normalise(Dsp.master(stereo, settings.fetch("master")), shape.fetch("ceiling_dbfs"))
      end

      # The pad goes through the lowpass sweep; the bells bypass it.
      def mix(settings, pad:, bells:, frames:)
        swept = bus(pad, frames).map { |channel| Dsp.lowpass_sweep(channel, settings.fetch("filter")) }
        swept.zip(bus(bells, frames)).map { |one, other| one.zip(other).map(&:sum) }
      end

      # A layer's notes over its defaults, with the surface's overrides between the two: a surface key
      # named "<layer>_<field>" sets that field, and one named after the layer keeps only that many notes.
      def notes_for(settings, shape:, layer:)
        defaults = settings.fetch(layer)
        base = defaults.except("notes").merge(surface_overrides(shape, layer))
        notes = defaults.fetch("notes").map { |note| base.merge(note) }
        notes.first(shape.fetch(layer, notes.size))
      end

      def surface_overrides(shape, layer)
        prefix = "#{layer}_"
        shape.filter_map { |key, value| [key.delete_prefix(prefix), value] if key.start_with?(prefix) }.to_h
      end

      def bus(notes, frames)
        out = [Array.new(frames, 0.0), Array.new(frames, 0.0)]

        notes.each_with_index do |note, order|
          note.fetch("copies", [{}]).each do |copy|
            voiced = note.merge(copy)
            pan_into(out, voice(voiced, frames:, order:), pan: voiced.fetch("pan", 0.5))
          end
        end
        out
      end

      # Equal-power pan, 0 hard left and 1 hard right.
      def pan_into(out, mono, pan:)
        left = Math.cos(pan * Math::PI / 2)
        right = Math.sin(pan * Math::PI / 2)
        mono.each_with_index do |sample, i|
          out[0][i] += sample * left
          out[1][i] += sample * right
        end
      end

      # One two-operator FM voice over the whole render, silent before its onset. The phases accumulate,
      # so the wow bends the pitch without a glitch.
      def voice(note, frames:, order: 0)
        out = oscillate(plan(note, order), frames)
        note["crush"] ? crushed(out, note) : out
      end

      def oscillate(plan, frames)
        out = Array.new(frames, 0.0)
        carrier = modulator = 0.0

        (plan[:start]...frames).each do |i|
          step = frequency(plan, i.to_f / RATE) / RATE
          carrier += step
          modulator += step * plan[:ratio]
          out[i] = sample(plan, (i - plan[:start]).to_f / RATE, carrier:, modulator:)
        end
        out
      end

      def crushed(samples, note)
        Dsp.hold(samples.map { |sample| Dsp.crush(sample, note.fetch("crush_bits")) }, note.fetch("hold", 1))
      end

      def sample(plan, seconds, carrier:, modulator:)
        tone = Math.sin((TAU * carrier) + (index_at(plan, seconds) * Math.sin(TAU * modulator)))
        tone * envelope(plan, seconds) * plan[:gain]
      end

      def plan(note, order)
        onset = (note.fetch("at_ms") + note.fetch("shift_ms", 0)) / 1000.0
        release_at = note["release_at_ms"] ? (note["release_at_ms"] / 1000.0) - onset : 0.0
        { start: (onset * RATE).round, onset:, order:, note:, release_at:,
          freq: midi_hz(note.fetch("midi")) * cents(note.fetch("detune_cents", 0)),
          ratio: note.fetch("ratio"), gain: note.fetch("gain"), wow: note["wow"] }
      end

      def midi_hz(midi) = 440.0 * (2.0**((midi - 69) / 12.0))

      def cents(amount) = 2.0**(amount / 1200.0)

      def frequency(plan, absolute)
        wow = plan[:wow]
        return plan[:freq] unless wow

        plan[:freq] * cents(wow.fetch("cents") * Math.sin((TAU * wow.fetch("hz") * absolute) + plan[:order]))
      end

      # A raised-cosine rise over attack_ms, a hold, then an exponential release with a time constant of
      # release_ms from release_at_ms; without release_at_ms the release starts at the onset, as a bell's does.
      def envelope(plan, seconds)
        note = plan[:note]
        rise = Dsp.raised_cosine(seconds * 1000.0 / note.fetch("attack_ms"))
        after = seconds - plan[:release_at]
        after.positive? ? rise * Math.exp(-after * 1000.0 / note.fetch("release_ms")) : rise
      end

      # The modulation index, which sets the brightness. With index_peak it swells from index_from to the
      # peak over index_ms and falls to index_to over index_fall_ms, as a brass note does; without it, it
      # decays from index_from toward index_to with a time constant of index_ms, as a bell does.
      def index_at(plan, seconds)
        note = plan[:note]
        span = note.fetch("index_ms") / 1000.0
        return brass_index(note, seconds:, span:) if note["index_peak"]

        to = note.fetch("index_to")
        to + ((note.fetch("index_from") - to) * Math.exp(-seconds / span))
      end

      def brass_index(note, seconds:, span:)
        from = note.fetch("index_from")
        peak = note.fetch("index_peak")
        fall = Dsp.raised_cosine((seconds - span) * 1000.0 / note.fetch("index_fall_ms"))
        from + ((peak - from) * Dsp.raised_cosine(seconds / span)) - ((peak - note.fetch("index_to")) * fall)
      end

      def wav(channels)
        count = channels.size

        pcm = channels.first.each_index.flat_map { |i| channels.map { |ch| (ch[i] * 32_767).round } }.pack("s<*")
        header = ["RIFF", 36 + pcm.bytesize, "WAVE", "fmt ", 16, 1, count, RATE, RATE * 2 * count, 2 * count, 16,
                  "data", pcm.bytesize]
        header.pack("a4Va4a4VvvVVvva4V") + pcm
      end
    end
  end

  class Voice
    # Historical house EQ, compressor and limiter. Native synthesis remains local.
    module Speech
      HOUSE_CHAIN = "highpass=f=58,lowshelf=f=125:g=1.2,equalizer=f=350:t=q:w=0.9:g=-0.8,equalizer=f=1250:t=q:w=1.0:g=-1.6,equalizer=f=2900:t=q:w=1.1:g=-0.6,highshelf=f=8500:g=1.5,lowpass=f=14500,acompressor=threshold=-19dB:ratio=1.45:attack=12:release=140:makeup=1,volume=12dB,alimiter=limit=0.98".freeze
      EDGE_VOICES = { "en" => "en-US-ChristopherNeural", "nb" => "nb-NO-PernilleNeural" }.freeze
      EDGE_PARALLEL = 6
      PLAYERS = [%w[afplay], %w[ffplay -nodisp -autoexit -loglevel error]].freeze
      # Spoken replies play about 2 dB under full scale; beats and chimes keep their own levels.
      REPLY_LEVEL = { "afplay" => %w[-v 0.8], "ffplay" => %w[-volume 80] }.freeze
      module_function

      def executable(name, env)
        env.fetch("PATH", "").split(File::PATH_SEPARATOR).map { |dir| File.expand_path(name, dir) }
           .find { |path| File.file?(path) && File.executable?(path) }
      end

      def render_file(path, text:, language: "en", env: ENV, runner: ProcessRunner)
        validate_render!(path, text, language, env)
        engine, ffmpeg = speech_tools(env)
        words = Voice.new(File.basename(engine), language: language).spoken(text)
        raise ArgumentError, "no speakable prose" if words.empty?
        raise ArgumentError, "shaped speech too large" if words.bytesize > Voice::MAX_SPEECH_BYTES

        Dir.mktmpdir("master-speech-") do |dir|
          mixed = File.join(dir, "house.wav")
          input = synthesis_input(runner, engine, language, words, dir, env)
          run!(runner, [ffmpeg, "-nostdin", "-hide_banner", "-loglevel", "error", *input,
                        "-af", speech_chain(env), "-ar", "24000", "-c:a", "pcm_s16le", mixed], dir)
          publish_wav!(path, mixed)
        end
      end

      # The house chain with the voice tone on top: the doubler and the room
      # ship on by default, and MASTER_VOICE_TONE swaps in an alternate tone.
      def speech_chain(env)
        "#{HOUSE_CHAIN},#{Voice.voice_tone_chain(env)}"
      end

      def synthesis_input(runner, engine, language, words, dir, env)
        return ["-f", "concat", "-safe", "0", "-i", edge_lines(runner, engine, language, words, dir)] if File.basename(engine) == "edge-tts"

        raw = File.join(dir, "native.wav")
        run!(runner, speech_argv(engine, language, words, raw, dir, env), dir)
        ["-i", raw]
      end

      # Renders, plays and discards a live reply.
      def play(text, language: "en", env: ENV, runner: ProcessRunner)
        player = PLAYERS.find { |argv| executable(argv.first, env) }
        raise ArgumentError, "local afplay or ffplay required" unless player

        Dir.mktmpdir("master-say-") do |dir|
          path = File.join(dir, "reply.wav")
          render_file(path, text: text, language: language, env: env, runner: runner)
          run!(runner, [executable(player.first, env), *player.drop(1), *REPLY_LEVEL.fetch(player.first), path], dir)
        end
      end

      # Christopher (or Pernille) speaks each planned line with its own
      # contour; ffmpeg joins the lines into one take for the house chain.
      def edge_lines(runner, engine, language, words, dir)
        lines = Shaping.performance(words, language).each_with_index.to_a
        parts = lines.each_slice(EDGE_PARALLEL).flat_map do |slice|
          workers = slice.map do |line, index|
            part = File.join(dir, format("line-%03d.mp3", index))
            argv = [engine, "--voice", EDGE_VOICES.fetch(language), format("--rate=%+d%%", line.rate),
                    format("--pitch=%+dHz", line.pitch), "--text=#{line.text}", "--write-media", part]
            [part, Thread.new do
              Thread.current.report_on_exception = false
              begin
                run!(runner, argv, dir)
                nil
              rescue StandardError => error
                error
              end
            end]
          end
          # Join the entire batch before reporting a failure or removing its
          # temporary directory. A failed line cannot leave sibling writers.
          errors = workers.map { |_, worker| worker.value }.compact
          raise errors.first unless errors.empty?

          workers.map(&:first)
        end
        list = File.join(dir, "lines.txt")
        File.write(list, parts.map { |part| "file '#{part}'\n" }.join)
        list
      end

      def validate_render!(path, text, language, env)
        raise ArgumentError, "voice rendering prohibited on production" if ProductionHost.detected?(env: env)
        raise ArgumentError, "language must be en or nb" unless %w[en nb].include?(language)
        raise ArgumentError, "speech input too large" if text.bytesize > Voice::MAX_SPEECH_BYTES
        raise ArgumentError, "speech input must be valid UTF-8" unless text.valid_encoding? && !text.include?("\0")
        raise Errno::EEXIST, path if File.exist?(path) || File.symlink?(path)
      end

      # Edge sends the spoken words to Microsoft; MASTER_TTS_ENGINE=say keeps them local.
      def speech_tools(env)
        names = %w[edge-tts say espeak-ng espeak]
        names &= [env["MASTER_TTS_ENGINE"]] unless env["MASTER_TTS_ENGINE"].to_s.empty?
        engine = names.filter_map { |name| executable(name, env) }.first
        ffmpeg = executable("ffmpeg", env)
        raise ArgumentError, "local say or eSpeak and ffmpeg required" unless engine && ffmpeg

        [engine, ffmpeg]
      end

      def speech_argv(engine, language, words, raw, dir, env)
        return [engine, "-v", language, "-w", raw, "--", words] unless File.basename(engine) == "say"

        native_voice = env["MASTER_SAY_VOICE"]
        raise ArgumentError, "set MASTER_SAY_VOICE to an installed Norwegian voice" if language == "nb" && native_voice.to_s.empty?

        input = File.join(dir, "speech.txt")
        File.write(input, words)
        argv = [engine, "-o", raw, "--data-format=LEI16@24000", "-f", input]
        argv += ["-v", native_voice] unless native_voice.to_s.empty?
        argv
      end

      def publish_wav!(path, mixed)
        bytes = File.binread(mixed)
        unless bytes.start_with?("RIFF") && bytes.byteslice(8, 4) == "WAVE" && bytes.bytesize > 44
          raise IOError, "invalid rendered WAV"
        end

        File.open(path, File::WRONLY | File::CREAT | File::EXCL, 0o600) { |file| file.write(bytes) }
        bytes.bytesize
      end

      def run!(runner, argv, dir)
        _, code = runner.capture(argv, cwd: dir, timeout: 120)
        raise IOError, "#{File.basename(argv.first)} failed (exit #{code})" unless code.zero?
      end
    end
  end
end
