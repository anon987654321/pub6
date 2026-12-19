# frozen_string_literal: true

# Ported FX emulation: Outboard rack strings, ConsoleStrip saturation and
# TapeHysteresis. These tests use short arrays so the DSP checks stay fast;
# the Outboard checks are pure string construction and need no ffmpeg.
require_relative "../../repligen/test/minitest_helper"
require_relative "../lib/fx_emulation"

class TestFxEmulation < Minitest::Test
  RATE = 8_000

  def sine(frequency:, rate: RATE, samples: 512, amplitude: 0.5)
    (0...samples).map do |i|
      amplitude * Math.sin(2.0 * Math::PI * frequency * i / rate)
    end
  end

  def max_deviation(left, right)
    left.zip(right).map { |a, b| (a - b).abs }.max
  end

  def test_donuts_chain_is_a_nonempty_comma_separated_filter_string
    chain = Dilla::Outboard.chain(:donuts, bpm: 90)

    refute_empty chain
    assert_includes chain, ","
    assert_includes chain, "acompressor"
    assert_includes chain, "equalizer"
    assert_includes chain, "asoftclip"
    parts = chain.split(",")
    assert_equal parts.length, parts.reject(&:empty?).length,
                 "no empty filter entries"
  end

  def test_unknown_rack_falls_back_to_donuts_and_reports_the_rack
    seen = []
    fallback = Dilla::Outboard.chain(:not_a_rack, bpm: 90, missing: ->(unit) { seen << unit })

    assert_equal Dilla::Outboard.chain(:donuts, bpm: 90), fallback
    assert_equal [:not_a_rack], seen
  end

  def test_fx_facade_delegates_to_outboard
    assert_equal Dilla::Outboard.chain(:donuts, bpm: 90),
                 Dilla::Fx.chain(:donuts, bpm: 90)
  end

  def test_console_strip_process_increases_harmonic_content_on_a_one_kilohertz_sine
    rate = RATE
    samples = sine(frequency: 1_000, rate: rate, samples: 1_024, amplitude: 0.5)

    dry = Dilla::ConsoleStrip.harmonics(samples, rate: rate, fundamental: 1_000, count: 3)
    wet = Dilla::ConsoleStrip.process(samples, rate: rate, seed: 1234)
    wet_harmonics = Dilla::ConsoleStrip.harmonics(wet, rate: rate, fundamental: 1_000, count: 3)

    assert_equal 3, dry.length
    assert_operator dry[1], :<, -60.0,
                    "the dry sine must have no meaningful 2nd harmonic"
    assert_operator wet_harmonics[1], :>, -30.0,
                    "the strip must add a 2nd harmonic"
    assert_operator wet_harmonics[2], :>, -60.0,
                    "the strip must add some 3rd harmonic"
  end

  def test_console_strip_process_is_deterministic_for_a_fixed_seed
    samples = sine(frequency: 220, rate: RATE, samples: 512, amplitude: 0.5)

    first = Dilla::ConsoleStrip.process(samples, rate: RATE, seed: 777)
    second = Dilla::ConsoleStrip.process(samples, rate: RATE, seed: 777)

    assert_equal first, second
    refute_equal samples, first
  end

  def test_tape_hysteresis_process_changes_a_sine_and_is_deterministic
    samples = sine(frequency: 220, rate: RATE, samples: 512, amplitude: 0.5)

    first = Dilla::TapeHysteresis.process(samples, drive: 1.0)
    second = Dilla::TapeHysteresis.process(samples, drive: 1.0)

    assert_equal samples.length, first.length
    assert_operator max_deviation(samples, first), :>, 1e-6,
                    "hysteresis must change the waveform"
    assert_equal first, second, "hysteresis must be deterministic"
  end

  def test_tape_hysteresis_apply_wow_changes_sample_positions
    samples = Array.new(2_000, 0.0)
    samples[1_000] = 1.0

    first = Dilla::TapeHysteresis.apply_wow(samples, rate: RATE, depth_ms: 2.0, seed: 7)
    second = Dilla::TapeHysteresis.apply_wow(samples, rate: RATE, depth_ms: 2.0, seed: 7)

    assert_equal samples.length, first.length
    refute_equal samples, first, "wow must move or interpolate the samples"
    assert_equal first, second, "wow must be deterministic for a fixed seed"

    # The impulse is no longer a single untouched sample at its original index;
    # the fractional delay has spread it into a short interpolation.
    indices = first.each_index.select { |i| first[i].abs > 1e-12 }
    assert_operator indices.length, :>, 1,
                    "expected the impulse to spread into an interpolation"
    refute_includes indices, 1_000,
                    "the impulse should no longer sit at its original sample"
  end
end