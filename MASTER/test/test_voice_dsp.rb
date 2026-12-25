# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/voice_sound"

class TestVoiceDsp < Minitest::Test
  Dsp = Master::Voice::BootSound::Dsp

  def test_aeval_applies_expression_per_sample
    result = Dsp.aeval([0.1, -0.2, 0.3], "s * 2")
    assert_in_delta 0.2, result[0], 0.0001
    assert_in_delta -0.4, result[1], 0.0001
    assert_in_delta 0.6, result[2], 0.0001
  end

  def test_aeval_index_expression
    result = Dsp.aeval([0.0, 0.0, 0.0], "i * 0.1")
    assert_in_delta 0.0, result[0], 0.0001
    assert_in_delta 0.1, result[1], 0.0001
    assert_in_delta 0.2, result[2], 0.0001
  end

  def test_aeval_invalid_expression_returns_original
    result = Dsp.aeval([0.5, -0.5], "this is not valid ruby!!!")
    assert_equal [0.5, -0.5], result
  end

  def test_acrusher_reduces_bits
    result = Dsp.acrusher([0.1, 0.3, 0.5, 0.7, 0.9], 2, 1)
    # 2 bits = 2 levels per side, so values quantize to -0.5, 0.0, 0.5
    assert result.all? { |v| v.abs <= 0.5 }
  end

  def test_acrusher_holds_between_taps
    result = Dsp.acrusher([0.1, 0.2, 0.3, 0.4, 0.5], 8, 2)
    assert_equal result[0], result[1]
    assert_equal result[2], result[3]
  end

  def test_asetrate_unchanged_at_ratio_one
    samples = [0.1, 0.2, 0.3, 0.4, 0.5]
    result = Dsp.asetrate(samples, 22_050, 22_050)
    assert_equal samples, result
  end

  def test_asetrate_doubles_speed_downsamples
    samples = [0.1, 0.2, 0.3, 0.4, 0.5]
    result = Dsp.asetrate(samples, 22_050, 11_025)
    assert_equal [0.1, 0.3, 0.5], result
  end

  def test_asetrate_halves_speed_upsamples
    samples = [0.1, 0.2, 0.3, 0.4, 0.5]
    result = Dsp.asetrate(samples, 11_025, 22_050)
    assert result.size > samples.size
  end

  def test_atempo_slower_produces_more_samples
    samples = [0.1, 0.2, 0.3, 0.4, 0.5]
    result = Dsp.atempo(samples, 0.5)
    assert result.size > samples.size
  end

  def test_atempo_faster_produces_fewer_samples
    samples = [0.1, 0.2, 0.3, 0.4, 0.5]
    result = Dsp.atempo(samples, 2.0)
    assert result.size < samples.size
  end

  def test_atempo_unchanged_at_one
    samples = [0.1, 0.2, 0.3]
    result = Dsp.atempo(samples, 1.0)
    assert_equal samples, result
  end

  def test_fm_modulate_produces_sine_range
    samples = [0.0] * 100
    result = Dsp.fm_modulate(samples, 440.0, 0.0, 22_050)
    assert result.all? { |v| v >= -1.0 && v <= 1.0 }
    refute result.all?(&:zero?)
  end

  def test_fm_modulate_index_shifts_frequency
    tone = [0.5] * 100
    unmodulated = Dsp.fm_modulate(tone, 440.0, 0.0, 22_050)
    modulated = Dsp.fm_modulate(tone, 440.0, 0.5, 22_050)
    refute_equal unmodulated, modulated
  end

  def test_crush_still_works
    result = Dsp.crush(0.37, 4)
    assert_in_delta 0.375, result, 0.0001
  end

  def test_hold_still_works
    result = Dsp.hold([0.1, 0.2, 0.3, 0.4], 2)
    assert_equal [0.1, 0.1, 0.3, 0.3], result
  end
end
