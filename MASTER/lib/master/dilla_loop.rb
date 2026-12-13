# frozen_string_literal: true

require_relative "voice_speech"

module Master
  # Render once through STUDIO. Keep the player in the foreground so Ctrl-C
  # stops its process group and removes the temporary take.
  class DillaLoop
    ENGINE = File.expand_path("../STUDIO/dilla/dilla.rb", ROOT)

    def initialize(env:, io:, ledger:, runner: ProcessRunner)
      @env, @io, @ledger, @runner = env, io, ledger, runner
    end

    def run
      return result("REFUSED", "Dilla is off-host only") if ProductionHost.detected?(env: @env)
      return result("INCONCLUSIVE", "STUDIO/dilla/dilla.rb is missing from this checkout") unless File.file?(ENGINE)

      player = Voice::Speech::PLAYERS.find { |cmd| Voice::Speech.executable(cmd.first, @env) }
      return result("INCONCLUSIVE", "install a local player: afplay or ffplay") unless player

      executable = Voice::Speech.executable(player.first, @env)
      Dir.mktmpdir("master-dilla-") do |dir|
        wav = File.join(dir, "beat.wav")
        return result("INCONCLUSIVE", "beat render failed; see Dilla receipt") unless render(wav, dir)

        Log.out("dilla", "repeating rendered WAV with #{player.first}; Ctrl-C stops", io: @io)
        loop do
          output, code = @runner.capture([executable, *player.drop(1), wav], cwd: dir, timeout: 60)
          next if code.zero? && output.empty?

          record("play", false, output)
          @io.puts(output) unless output.empty?
          return result("INCONCLUSIVE", "local player reported a problem (exit #{code})")
        end
      end
    rescue Interrupt
      record("stop", true, "interrupted; process group closed; audible playback unverified")
      result("PASS", "Dilla stopped; audible playback unverified")
    end

    private

    def render(wav, dir)
      Log.out("dilla", "rendering four bars locally; Ctrl-C cancels", io: @io)
      argv = [RbConfig.ruby, ENGINE, "--random", "--bars", "4", "--no-video", "--sample-loop", "", "--out", wav]
      output, code = @runner.capture(argv, cwd: dir, timeout: 120)
      ok = code.zero? && File.file?(wav) && File.size(wav) > 44 &&
        File.binread(wav, 12).match?(/\ARIFF.{4}WAVE/nm)
      record("render", ok, output)
      @io.puts(output) unless ok || output.empty?
      ok
    end

    def record(stage, ok, output)
      @ledger.record(tool: "dilla", target: stage, ok:, output:)
    end

    def result(status, reason)
      Result.new(status:, reason:, reply: "")
    end
  end
end
