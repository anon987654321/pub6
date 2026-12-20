# frozen_string_literal: true

require_relative "helper"

class TestVoice < Minitest::Test
  include TestHelpers

  def test_replacement_waits_for_a_slow_player_and_stop_is_repeatable
    Dir.mktmpdir do |dir|
      marker = File.join(dir, "stopped")
      child = 'trap("TERM") { sleep 0.04; File.write(ARGV.first, "done"); exit! }; puts "ready"; STDOUT.flush; sleep 5'
      started = []
      spawn_player = lambda do |_argv|
        started << File.exist?(marker)
        IO.pipe do |reader, writer|
          pid = Process.spawn(RbConfig.ruby, "-e", child, marker, out: writer, pgroup: true)
          writer.close
          assert_equal "ready\n", reader.gets
          pid
        end
      end
      voice = Master::Voice.new("say", spawner: spawn_player)
      voice.speak("First.")
      voice.speak("Second.")
      assert_equal [false, true], started
      File.unlink(marker)
      voice.stop
      voice.stop
      assert_equal "done", File.read(marker)
    ensure
      voice&.stop
    end
  end

  def test_council_voices_are_distinct_and_stable_across_engines
    { "say" => %w[A B], "espeak" => [] }.each do |engine, voices|
      names = [0, 1, 0].map { |i| Master::Voice.council_argv(engine, "Hello", {}, i, voices).fetch(2) }
      refute_equal names.first, names[1]
      assert_equal names.first, names.last
    end
  end

  def with_engine(name)
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, name), "#!/bin/sh\n")
      File.chmod(0o755, File.join(dir, name))
      yield({ "PATH" => dir })
    end
  end

  def test_on_by_default_in_a_terminal
    with_engine("espeak-ng") do |env|
      assert_equal "espeak-ng", Master::Voice.from_env(env, tty: true, log: quiet_log).engine
    end
  end

  def test_silenced_by_master_tts_zero_and_off_when_piped
    with_engine("say") do |env|
      assert_nil Master::Voice.from_env(env.merge("MASTER_TTS" => "0"), tty: true, log: quiet_log)
      assert_nil Master::Voice.from_env(env, tty: false, log: quiet_log)
      refute_nil Master::Voice.from_env(env.merge("MASTER_TTS" => "1"), tty: false, log: quiet_log)
    end
  end

  def test_android_speech_is_explicit_and_prefers_native_engine
    with_engine("termux-tts-speak") do |env|
      env = env.merge("TERMUX_VERSION" => "fixture")
      assert_nil Master::Voice.from_env(env, tty: true, log: quiet_log)
      voice = Master::Voice.from_env(env.merge("MASTER_TTS" => "1", "MASTER_TTS_LANG" => "nb"), tty: true, log: quiet_log)
      assert_equal ["termux-tts-speak", "-l", "nb", "--", "Hei."], voice.speech_argv("Hei.")
    end
  end

  def test_termux_capture_is_bounded_and_does_not_stop_foreign_recording
    Dir.mktmpdir do |dir|
      calls = []
      runner = Object.new
      runner.define_singleton_method(:capture) do |argv, cwd:, timeout:|
        calls << argv
        case argv
        when ["termux-microphone-record", "-i"]
          [JSON.generate(isRecording: true, outputFile: "/another/recording.m4a"), 0]
        else
          if argv.first == "termux-microphone-record"
            File.write(argv[2], "audio")
            ["Recording started: #{argv[2]}", 0]
          else
            File.write(argv.last, "pcm")
            ["", 0]
          end
        end
      end
      result = Master::Voice.record_termux(dir, StringIO.new, runner, wait: -> {})
      assert_equal File.join(dir, "speech.wav"), result
      assert_includes calls.first, "8"
      assert_equal %w[termux-microphone-record termux-microphone-record ffmpeg], calls.map(&:first)
      refute_includes calls, ["termux-microphone-record", "-q"]
    end
  end

  def test_missing_engine_is_reported_not_hidden
    log = quiet_log
    assert_nil Master::Voice.from_env({ "PATH" => "/nonexistent" }, tty: true, log: log)
    assert_match(/voice0: off: no speech engine found/, log.lines.first)
  end

  def test_speaks_prose_only_as_an_argument_vector
    spoken = []
    voice = Master::Voice.new("say", spawner: ->(argv) { spoken << argv && nil })
    voice.speak("Fixed **a.rb**; see `ruby -c`.\n```ruby\nx = 1\n```\nhttps://brgen.no\n\nstatus: PASS")
    assert_equal [["say", "--", "Fixed a.rb; see."]], spoken
  end

  def test_prose_never_becomes_an_engine_option
    (Master::Voice::ENGINES - ["edge-tts"]).each do |engine|
      assert_equal ["--", "-o/tmp/x hello"], Master::Voice.new(engine).speech_argv("-o/tmp/x hello").last(2), engine
    end
  end

  def test_local_transcription_uses_only_private_files_and_argument_vectors
    with_engine("rec") do |env|
      dir = env.fetch("PATH")
      File.write(File.join(dir, "whisper-cli"), "")
      File.chmod(0o755, File.join(dir, "whisper-cli"))
      model = File.join(dir, "model.bin")
      File.write(model, "model")
      calls = []
      runner = Object.new
      runner.define_singleton_method(:capture) do |argv, cwd:, timeout:|
        calls << [argv, cwd, timeout]
        if argv.first == "rec"
          File.write(argv[8], "audio")
        else
          File.write("#{argv.last}.txt", "Hello MASTER.\n")
        end
        ["", 0]
      end
      assert_equal "Hello MASTER.", Master::Voice.transcribe(
        env: env.merge("MASTER_WHISPER_MODEL" => model), io: StringIO.new, runner: runner)
      assert_equal %w[rec whisper-cli], calls.map { |argv, _, _| argv.first }
      refute File.exist?(calls.first[1])
    end
  end

  def test_an_installed_whisper_model_is_found_by_convention
    Dir.mktmpdir do |home|
      assert_nil Master::Voice.whisper_model("HOME" => home)
      shared = File.join(home, ".local/share/whisper")
      FileUtils.mkdir_p(shared)
      File.write(File.join(shared, "ggml-small.bin"), "m")
      File.write(File.join(shared, "ggml-base.bin"), "m")
      assert_equal File.join(shared, "ggml-base.bin"), Master::Voice.whisper_model("HOME" => home), "the lighter model wins"
      assert_equal "/explicit.bin", Master::Voice.whisper_model("HOME" => home, "MASTER_WHISPER_MODEL" => "/explicit.bin")
    end
  end

  def test_a_multilingual_model_detects_the_spoken_language
    assert_equal "auto", Master::Voice.whisper_language("/m/ggml-base.bin")
    assert_equal "en", Master::Voice.whisper_language("/m/ggml-base.en.bin")
  end

  def test_technical_speech_preserves_written_transcript_and_uses_selected_language
    text = "Version v4.0.5, 2 GB and 3/4 tests."
    original = text.dup
    assert_equal "Version 4 point 0 point 5, 2 gigabytes and 3 of 4 tests.", Master::Voice.new("say").spoken(text)
    assert_equal original, text
    assert_equal "1 mebibyte, 2 gibibytes.", Master::Voice.new("say").spoken("1 MiB, 2 GiB.")
    assert_equal "version 4 point 0 point 5", Master::Voice.new("say").spoken("v4.0.5")
    assert_equal "2 gigabyte og 3 av 4.", Master::Voice.new("say", language: "nb").spoken("2 GB og 3/4.")
  end

  def test_long_prose_is_not_silently_cut
    voice = Master::Voice.new("say")
    text = "word " * 400
    assert_equal text.strip, voice.spoken(text)
  end

  def test_edge_needs_its_house_chain_and_a_player
    with_engine("edge-tts") do |env|
      refute Master::Voice.usable?("edge-tts", env)
      %w[ffmpeg afplay].each { |tool| File.write(File.join(env["PATH"], tool), ""); File.chmod(0o755, File.join(env["PATH"], tool)) }
      voice = Master::Voice.from_env(env, tty: true, log: quiet_log)
      assert_equal "edge-tts", voice.engine
      assert_equal ["voice", "say", "en", "--", "Hello."], voice.speech_argv("Hello.").drop(2)
    end
  end

  def test_each_reply_is_spoken_in_its_own_language
    spoken = []
    voice = Master::Voice.new("edge-tts", language: "en", spawner: ->(argv) { spoken << argv.drop(2).first(3); nil })
    voice.speak("Ja, jeg snakker norsk. Hvordan kan jeg hjelpe deg?")
    voice.speak("Hi! How can I help?")
    voice.speak("Klart, Pernille-stemmen.")
    assert_equal [%w[voice say nb], %w[voice say en], %w[voice say nb]], spoken
    assert_equal "nb", Master::Voice.language_of("OK.", fallback: "nb"), "an unclear reply keeps the session's language"
    assert_equal "en", Master::Voice.language_of("I cannot look up Ragnhild Mæhle online from this chat.")
  end

  def test_nothing_to_say_spawns_nothing
    voice = Master::Voice.new("say", spawner: ->(_) { flunk "spawned for empty prose" })
    voice.speak("```\ncode only\n```\nstatus: PASS")
  end
end
