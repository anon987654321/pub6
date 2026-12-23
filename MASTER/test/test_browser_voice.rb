# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/voice_shaping"

class TestBrowserVoice < Minitest::Test
  def test_browser_voice_returns_preset_for_known_character
    preset = Master::Voice.browser_voice("archivist")
    assert preset.is_a?(Hash)
    assert_equal -8, preset["rate"]
    assert_equal -3, preset["pitch"]
    assert_equal 1.0, preset["ratio"]
    assert_equal -4, preset["detune_cents"]
    assert_equal 0.09, preset["gain"]
    assert_equal 1.2, preset.fetch("eq_tilt").fetch("low")
    assert_equal 0.8, preset.fetch("eq_tilt").fetch("high")
  end

  def test_browser_voice_returns_preset_for_engineer
    preset = Master::Voice.browser_voice("engineer")
    assert_equal 2, preset["rate"]
    assert_equal 4, preset["pitch"]
    assert_equal 2.0, preset["ratio"]
    assert_equal 8, preset["detune_cents"]
    assert_equal 0.11, preset["gain"]
  end

  def test_browser_voice_returns_preset_for_archivist_nb
    preset = Master::Voice.browser_voice("archivist_nb")
    assert_equal -8, preset["rate"]
    assert_equal -3, preset["pitch"]
    assert_equal 0.09, preset["gain"]
  end

  def test_browser_voice_returns_nil_for_unknown_character
    assert_nil Master::Voice.browser_voice("nonexistent_character")
  end

  def test_apply_browser_voice_adjusts_rate_and_pitch
    line = Master::Voice::Shaping::Line.new("hello world", 0, 0)
    result = Master::Voice.apply_browser_voice(line, "engineer")
    assert_equal 2, result.rate
    assert_equal 4, result.pitch
    assert_equal "hello world", result.text
  end

  def test_apply_browser_voice_returns_line_unchanged_for_unknown_character
    line = Master::Voice::Shaping::Line.new("hello world", 0, 0)
    result = Master::Voice.apply_browser_voice(line, "nonexistent")
    assert_equal line, result
  end

  def test_apply_browser_voice_preserves_text
    line = Master::Voice::Shaping::Line.new("This is a test.", 5, -2)
    result = Master::Voice.apply_browser_voice(line, "archivist")
    assert_equal "This is a test.", result.text
    assert_equal -3, result.rate
    assert_equal -5, result.pitch
  end

  def test_browser_payload_carries_only_the_buildable_lanes
    payload = Master::Voice.browser_payload
    assert_equal %w[archivist archivist_nb engineer], payload.fetch("characters").keys.sort
    payload.fetch("characters").each_value do |utterance|
      assert utterance.keys.all? { |key| %w[rate pitch].include?(key) }
      assert utterance["rate"].is_a?(Numeric) && utterance["pitch"].is_a?(Numeric)
    end
    room = payload.fetch("room")
    assert_equal({ "hz" => 0.18, "cents" => 7 }, room.fetch("wow"))
    assert room["carrier_hz"].positive? && room["gain"].positive?
    assert room["attack_ms"].positive? && room["release_ms"].positive?
  end
end
