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
      module_function

      def executable(name, env)
        env.fetch("PATH", "").split(File::PATH_SEPARATOR).map { |dir| File.expand_path(name, dir) }
           .find { |path| File.file?(path) && File.executable?(path) }
      end

      def render_file(path, text:, language: "en", env: ENV, runner: ProcessRunner)
        raise ArgumentError, "voice rendering prohibited on production" if ProductionHost.detected?(env: env)
        validate_speech!(path, text, language)

        engine, ffmpeg = resolve_engines(env)
        words = Voice.new(File.basename(engine), language: language).spoken(text)
        raise ArgumentError, "no speakable prose" if words.empty?
        raise ArgumentError, "shaped speech too large" if words.bytesize > Voice::MAX_SPEECH_BYTES

        Dir.mktmpdir("master-speech-") do |dir|
          write_rendered(path, runner, engine, ffmpeg, words, language, env, dir)
        end
      end

      def validate_speech!(path, text, language)
        raise ArgumentError, "language must be en or nb" unless %w[en nb].include?(language)
        raise ArgumentError, "speech input too large" if text.bytesize > Voice::MAX_SPEECH_BYTES
        raise ArgumentError, "speech input must be valid UTF-8" unless text.valid_encoding? && !text.include?("\0")
        raise Errno::EEXIST, path if File.exist?(path) || File.symlink?(path)
      end

      def resolve_engines(env)
        engine = %w[say espeak-ng espeak].filter_map { |name| executable(name, env) }.first
        ffmpeg = executable("ffmpeg", env)
        raise ArgumentError, "local say or eSpeak and ffmpeg required" unless engine && ffmpeg

        [engine, ffmpeg]
      end

      # Synthesize with the native engine, apply the historical house chain
      # and atomically publish the WAV at the requested path.
      def write_rendered(path, runner, engine, ffmpeg, words, language, env, dir)
        raw = File.join(dir, "native.wav")
        mixed = File.join(dir, "house.wav")
        run!(runner, synthesis_argv(engine, raw, words, language, env, dir), dir)
        run!(runner, [ffmpeg, "-nostdin", "-hide_banner", "-loglevel", "error", "-i", raw,
                      "-af", HOUSE_CHAIN, "-ar", "24000", "-c:a", "pcm_s16le", mixed], dir)
        bytes = File.binread(mixed)
        unless bytes.start_with?("RIFF") && bytes.byteslice(8, 4) == "WAVE" && bytes.bytesize > 44
          raise IOError, "invalid rendered WAV"
        end

        File.open(path, File::WRONLY | File::CREAT | File::EXCL, 0o600) { |file| file.write(bytes) }
        bytes.bytesize
      end

      def synthesis_argv(engine, raw, words, language, env, dir)
        if File.basename(engine) == "say"
          native_voice = env["MASTER_SAY_VOICE"]
          if language == "nb" && native_voice.to_s.empty?
            raise ArgumentError, "set MASTER_SAY_VOICE to an installed Norwegian voice"
          end

          input = File.join(dir, "speech.txt")
          File.write(input, words)
          argv = [engine, "-o", raw, "--data-format=LEI16@24000", "-f", input]
          native_voice.to_s.empty? ? argv : argv + ["-v", native_voice]
        else
          [engine, "-v", language, "-w", raw, "--", words]
        end
      end

      def run!(runner, argv, dir)
        _, code = runner.capture(argv, cwd: dir, timeout: 120)
        raise IOError, "#{File.basename(argv.first)} failed (exit #{code})" unless code.zero?
      end
    end
  end
end
