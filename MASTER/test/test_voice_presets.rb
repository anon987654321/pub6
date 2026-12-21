# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/voice_shaping"

class TestVoicePresets < Minitest::Test
  def test_voice_preset_returns_neutral_by_default
    preset = Master::Voice.voice_preset("neutral")
    assert preset.is_a?(Hash)
    assert_equal 0, preset["rate"]
    assert_equal 0, preset["pitch"]
  end

  def test_voice_preset_returns_calm
    preset = Master::Voice.voice_preset("calm")
    assert_equal -6, preset["rate"]
    assert_equal -4, preset["pitch"]
  end

  def test_voice_preset_returns_alert
    preset = Master::Voice.voice_preset("alert")
    assert_equal 6, preset["rate"]
    assert_equal 5, preset["pitch"]
  end

  def test_voice_preset_returns_grave
    preset = Master::Voice.voice_preset("grave")
    assert_equal -10, preset["rate"]
    assert_equal -6, preset["pitch"]
  end

  def test_voice_preset_falls_back_to_neutral_for_unknown
    preset = Master::Voice.voice_preset("nonexistent")
    assert_equal 0, preset["rate"]
    assert_equal 0, preset["pitch"]
  end

  def test_apply_voice_preset_adjusts_rate_and_pitch
    line = Master::Voice::Shaping::Line.new("hello world", 0, 0)
    result = Master::Voice.apply_voice_preset(line, "alert")
    assert_equal 6, result.rate
    assert_equal 5, result.pitch
    assert_equal "hello world", result.text
  end

  def test_apply_voice_preset_preserves_text
    line = Master::Voice::Shaping::Line.new("This is a test.", 5, -2)
    result = Master::Voice.apply_voice_preset(line, "calm")
    assert_equal "This is a test.", result.text
    assert_equal -1, result.rate
    assert_equal -6, result.pitch
  end

  def test_default_tone_ships_doubler_and_room
    chain = Master::Voice.voice_tone("default")
    assert_includes chain, "chorus"
    assert_includes chain, "aecho"
  end

  def test_alternate_tones_replace_the_default_pair
    %w[ionosphere midnight shortwave fm warm].each do |name|
      chain = Master::Voice.voice_tone(name)
      refute_equal Master::Voice.voice_tone("default"), chain
    end
  end

  def test_fm_tone_has_flanger_for_modulation_character
    chain = Master::Voice.voice_tone("fm")
    assert_includes chain, "flanger"
    assert_includes chain, "chorus"
  end

  def test_warm_tone_is_softer_than_default
    chain = Master::Voice.voice_tone("warm")
    refute_equal Master::Voice.voice_tone("default"), chain
  end

  def test_default_tone_now_includes_flanger
    chain = Master::Voice.voice_tone("default")
    assert_includes chain, "flanger"
  end

  def test_unknown_tone_falls_back_to_default
    assert_equal Master::Voice.voice_tone("default"), Master::Voice.voice_tone("nonexistent")
  end

  def test_tone_chain_reads_the_environment
    assert_equal Master::Voice.voice_tone("midnight"), Master::Voice.voice_tone_chain("MASTER_VOICE_TONE" => "midnight")
    assert_equal Master::Voice.voice_tone("default"), Master::Voice.voice_tone_chain({})
  end

  def test_voice_tone_cli_returns_a_result_not_nil
    require_relative "../lib/master/cli"
    cli = Master::CLI.new(io: StringIO.new, provider: nil, voice: nil, root: Dir.pwd, env: {})
    result = cli.send(:voice_tone, [])
    assert_instance_of Master::Result, result
    assert_equal "PASS", result.status
    assert_includes result.reason, "chorus"
  end
end
