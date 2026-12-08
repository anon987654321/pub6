# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/voice_sound"

class TestVoiceSound < Minitest::Test
  Sound = Master::Voice::BootSound

  def test_historical_score_has_two_bounded_surfaces
    score = Sound.config
    assert_equal 2.2, Sound.surface_settings(score, :cli).fetch("seconds")
    assert_equal 3.2, Sound.surface_settings(score, :web).fetch("seconds")
    assert_equal [41, 48, 52, 57, 67], score.fetch("pad").fetch("notes").map { |note| note.fetch("midi") }
  end

  def test_cli_render_is_deterministic_stereo_pcm_with_the_declared_peak
    score = Sound.config
    channels = Sound.render(score)
    frames = (2.2 * Sound::RATE).round
    assert_equal [frames, frames], channels.map(&:size)
    refute_equal channels.first, channels.last
    assert channels.flatten.all?(&:finite?)
    peak = channels.flatten.map(&:abs).max
    assert_in_delta 10**(-18.5 / 20.0), peak, 0.00001
    wav = Sound.wav(channels)
    assert_equal "RIFF", wav.byteslice(0, 4)
    assert_equal "WAVE", wav.byteslice(8, 4)
    assert_equal 2, wav.byteslice(22, 2).unpack1("v")
    assert_equal 22_050, wav.byteslice(24, 4).unpack1("V")
    assert_equal 44 + frames * 4, wav.bytesize
    assert_equal wav, Sound.wav(Sound.render(score))
  end

  def test_refuses_production_before_rendering
    assert_raises(ArgumentError) { Sound.render_file("/no-output.wav", env: { "MASTER_PRODUCTION" => "1" }) }
  end

  def test_render_does_not_overwrite_existing_file
    Dir.mktmpdir do |dir|
      path = File.join(dir, "voice.wav")
      File.write(path, "original")
      assert_raises(Errno::EEXIST) { Sound.render_file(path) }
      assert_equal "original", File.read(path)
    end
  end
end
