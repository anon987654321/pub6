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
end
