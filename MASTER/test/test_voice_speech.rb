# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/voice_speech"

class TestVoiceSpeech < Minitest::Test
  Speech = Master::Voice::Speech

  def test_filler_goes_but_a_hedged_negation_keeps_its_meaning
    assert_equal "It works.", Master::Voice.spoken("It really works.")
    ["It is not really a bug.", "It doesn't really work.", "It doesn’t really work."].each do |text|
      assert_equal text, Master::Voice.spoken(text)
    end
  end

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
      assert_includes calls.last.join(" "), Speech::HOUSE_CHAIN
      refute File.exist?(calls.first[1])
      assert_raises(Errno::EEXIST) { Speech.render_file(path, text: "x", env: {"PATH" => dir}, runner: runner) }
    end
  end

  def test_default_render_applies_doubler_and_room_and_tone_can_swap
    Dir.mktmpdir do |dir|
      %w[espeak ffmpeg].each { |name| File.write(File.join(dir, name), ""); File.chmod(0o700, File.join(dir, name)) }
      runner = Object.new
      calls = []
      runner.define_singleton_method(:capture) do |argv, cwd:, timeout:|
        calls << argv
        target = File.basename(argv.first) == "espeak" ? argv[argv.index("-w") + 1] : argv.last
        File.binwrite(target, "RIFF" + "\0" * 4 + "WAVE" + "\0" * 80)
        ["", 0]
      end
      Speech.render_file(File.join(dir, "speech.wav"), text: "hello", env: {"PATH" => dir}, runner: runner)
      chain = calls.last.find { |arg| arg.start_with?("highpass=f=58") }
      assert_includes chain, "chorus"
      assert_includes chain, "aecho"
      Speech.render_file(File.join(dir, "speech2.wav"), text: "hello", env: {"PATH" => dir, "MASTER_VOICE_TONE" => "midnight"}, runner: runner)
      swap = calls.last.find { |arg| arg.start_with?("highpass=f=58") }
      assert_includes swap, "lowpass=f=6000"
      refute_includes swap, "chorus"
    end
  end

  def test_edge_speaks_each_planned_line_as_christopher_then_one_house_take
    Dir.mktmpdir do |dir|
      %w[edge-tts ffmpeg].each { |name| File.write(File.join(dir, name), ""); File.chmod(0o700, File.join(dir, name)) }
      calls = Queue.new
      runner = Object.new
      runner.define_singleton_method(:capture) do |argv, cwd:, timeout:|
        calls << argv
        File.binwrite(argv.last, "RIFF" + "\0" * 4 + "WAVE" + "\0" * 80)
        ["", 0]
      end
      Speech.render_file(File.join(dir, "speech.wav"), text: "It works! Is it lively?", env: {"PATH" => dir}, runner: runner)
      calls = Array.new(calls.size) { calls.pop }
      edge = calls.select { |argv| File.basename(argv.first) == "edge-tts" }
      assert_operator edge.size, :>=, 2
      assert(edge.all? { |argv| argv[argv.index("--voice") + 1] == "en-US-ChristopherNeural" })
      assert_includes edge.map(&:to_a).flatten, "--text=Is it lively?"
      assert_includes calls.last, "concat"
      assert_includes calls.last.join(" "), Speech::HOUSE_CHAIN
    end
  end

  def test_failed_edge_line_waits_for_other_workers_before_cleanup
    Dir.mktmpdir do |dir|
      %w[edge-tts ffmpeg].each { |name| File.write(File.join(dir, name), ""); File.chmod(0o700, File.join(dir, name)) }
      runner = Object.new
      completed = Queue.new
      workdirs = Queue.new
      runner.define_singleton_method(:capture) do |argv, cwd:, timeout:|
        workdirs << cwd
        if argv.any? { |arg| arg.start_with?("--text=It works!") }
          ["", 1]
        else
          sleep 0.02
          File.binwrite(argv.last, "synthetic")
          completed << argv.last
          ["", 0]
        end
      end
      target = File.join(dir, "speech.wav")
      assert_raises(IOError) do
        Speech.render_file(target, text: "It works! Is it lively?", env: { "PATH" => dir }, runner:)
      end
      assert_operator completed.size, :>=, 1
      refute File.exist?(target)
      refute File.exist?(workdirs.pop)
    end
  end

  def test_engine_choice_keeps_speech_local_when_asked
    Dir.mktmpdir do |dir|
      %w[edge-tts say ffmpeg].each { |name| File.write(File.join(dir, name), ""); File.chmod(0o700, File.join(dir, name)) }
      assert_equal "edge-tts", File.basename(Speech.speech_tools({"PATH" => dir}).first)
      assert_equal "say", File.basename(Speech.speech_tools({"PATH" => dir, "MASTER_TTS_ENGINE" => "say"}).first)
    end
  end

  def test_performance_is_deterministic_lively_and_plain_for_grave_news
    shaping = Master::Voice::Shaping
    cues = shaping::INTERJECTIONS.fetch("en")
    happy = "We shipped it! The tests pass. Want to hear more?"
    lines = shaping.performance(happy, "en")
    assert_equal lines, shaping.performance(happy, "en")
    assert_includes cues[:laugh], lines[lines.index { |line| line.text == "We shipped it!" } + 1].text
    assert_operator lines.find { |line| line.text == "Want to hear more?" }.pitch, :>, 0
    contrast = shaping.performance("Good news. But not yet.", "en").map(&:text)
    assert_includes cues[:sigh], contrast[contrast.index("But not yet.") - 1]
    grave = shaping.performance("The deploy failed. Data was lost!", "en")
    assert_equal ["The deploy failed.", "Data was lost!"], grave.map(&:text)
    assert(grave.all? { |line| line.pitch.negative? })
    assert_equal ["One. Two. Three."], shaping.phrases(%w[One. Two. Three.]).map(&:first)
  end

  def test_concise_speech_drops_padding_but_keeps_meaning
    shaping = Master::Voice::Shaping
    assert_equal "It could break, so we rebuilt it to be safe.",
                 shaping.concise("Certainly! It could really break, so we basically rebuilt it in order to be safe.", "en")
    assert_equal "We stopped because it might fail.", shaping.concise("We stopped due to the fact that it might fail.", "en")
    assert_equal "Just one very small file.", shaping.concise("Just one very small file.", "en")
    assert_equal "Bare én fil, faktisk.", shaping.concise("Bare én fil, faktisk.", "nb")
  end

  def test_production_refuses_before_dependency_discovery
    assert_raises(ArgumentError) do
      Speech.render_file("/no-output.wav", text: "hello", env: {"MASTER_PRODUCTION" => "1"})
    end
  end

  # Norwegian is the default product language and stdin carries bytes, not a
  # declared encoding. The house voice must shape æøå instead of raising on a
  # binary-tagged string.
  def test_norwegian_stdin_is_shaped_as_utf8_text
    Dir.mktmpdir do |dir|
      args_file = File.join(dir, "espeak-args")
      wav = %q{"RIFF" + [0, 0, 0, 0].pack("C*") + "WAVE" + ("\0" * 80)}
      File.write(File.join(dir, "espeak"), <<~RUBY)
        #!/usr/bin/env ruby
        File.write(#{args_file.dump}, ARGV.join("\\n"))
        File.binwrite(ARGV[ARGV.index("-w") + 1], #{wav})
      RUBY
      File.write(File.join(dir, "ffmpeg"), <<~RUBY)
        #!/usr/bin/env ruby
        File.binwrite(ARGV.last, #{wav})
      RUBY
      %w[espeak ffmpeg].each { |name| File.chmod(0o700, File.join(dir, name)) }
      output = File.join(dir, "speech.wav")
      cli = Master::CLI.new(io: StringIO.new, provider: nil, voice: nil, root: dir,
                            input: StringIO.new("Prøven er grønn og blå.".b),
                            env: { "PATH" => dir })
      result = cli.send(:render_speech, [output, "nb"])
      assert_equal "PASS", result.status, result.reason
      assert_includes File.read(args_file), "Prøven"
    end
  end

  def test_invalid_utf8_stdin_is_refused_before_synthesis
    Dir.mktmpdir do |dir|
      output = File.join(dir, "speech.wav")
      cli = Master::CLI.new(io: StringIO.new, provider: nil, voice: nil, root: dir,
                            input: StringIO.new("\xC3\x28".b), env: { "PATH" => dir })
      result = cli.send(:render_speech, [output, "nb"])
      assert_equal "REFUSED", result.status
      refute File.exist?(output)
    end
  end
end
