# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/voice_speech"

class TestVoiceSpeech < Minitest::Test
  Speech = Master::Voice::Speech

  def test_local_native_engine_and_historical_filter
    Dir.mktmpdir do |dir|
      %w[espeak ffmpeg].each { |name| File.write(File.join(dir, name), ""); File.chmod(0o700, File.join(dir, name)) }
      runner = Object.new
      calls = []
      runner.define_singleton_method(:capture) do |argv, cwd:, timeout:|
        calls << [argv, cwd, timeout]
        target = File.basename(argv.first) == "espeak" ? argv[argv.index("-w") + 1] : argv.last
        File.binwrite(target, "RIFF" + "\0" * 4 + "WAVE" + "\0" * 80)
        ["", 0]
      end
      path = File.join(dir, "speech.wav")
      assert_operator Speech.render_file(path, text: "2 GB", env: {"PATH" => dir}, runner: runner), :>, 44
      assert_equal "2 gigabytes", calls.first.first.last
      assert_includes calls.last.first, Speech::HOUSE_CHAIN
      refute File.exist?(calls.first[1])
      assert_raises(Errno::EEXIST) { Speech.render_file(path, text: "x", env: {"PATH" => dir}, runner: runner) }
    end
  end

  def test_production_refuses_before_dependency_discovery
    assert_raises(ArgumentError) do
      Speech.render_file("/no-output.wav", text: "hello", env: {"MASTER_PRODUCTION" => "1"})
    end
  end
end
