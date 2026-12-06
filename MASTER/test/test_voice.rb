# frozen_string_literal: true

require_relative "helper"

class TestVoice < Minitest::Test
  include TestHelpers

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

  def test_silenced_by_master_tts_zero
    with_engine("say") do |env|
      assert_nil Master::Voice.from_env(env.merge("MASTER_TTS" => "0"), tty: true, log: quiet_log)
    end
  end

  def test_off_when_piped_unless_forced
    with_engine("say") do |env|
      assert_nil Master::Voice.from_env(env, tty: false, log: quiet_log)
      refute_nil Master::Voice.from_env(env.merge("MASTER_TTS" => "1"), tty: false, log: quiet_log)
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
    assert_equal [["say", "Fixed a.rb; see."]], spoken
  end

  def test_nothing_to_say_spawns_nothing
    voice = Master::Voice.new("say", spawner: ->(_) { flunk "spawned for empty prose" })
    voice.speak("```\ncode only\n```\nstatus: PASS")
  end
end
