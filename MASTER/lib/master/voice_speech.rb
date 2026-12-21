# frozen_string_literal: true

require "tmpdir"
require_relative "voice"
require_relative "process_runner"
require_relative "production_host"

module Master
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
