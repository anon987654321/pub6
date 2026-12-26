# frozen_string_literal: true

require_relative "../../repligen/test/minitest_helper"
require_relative "../../repligen/subprocess"
require_relative "../lib/analog_synth"
require "ostruct"

class TestAnalogSynth < Minitest::Test
  include FfmpegAvailable

  def test_seeded_voice_drift_preserves_unison_intervals
    synth = Dilla::AnalogSynth
    pairs = []
    capture = ->(_left, _right, _spec, hz, *) { pairs << hz.map { |f| 1200 * Math.log2(f / 220.0) } }
    synth.stub(:render_frames!, capture) do
      [7, 7, 11, 29, 37].each do |seed|
        synth.render_note!([0.0], [0.0], patch: :poly_strings, hz: 220.0, at: 0, held: 1, seed: seed)
      end
    end
    assert_equal pairs.first, pairs[1]
    refute_equal pairs.first, pairs[2]
    pairs.each do |low, high|
      assert_in_delta 10.0, high - low, 1e-8
      assert_includes(-4.0..4.0, low + 4.0)
    end
  end

  def test_filter_opens_and_returns_to_base_during_release
    synth = Dilla::AnalogSynth
    cutoffs = []
    ladder = Object.new
    ladder.define_singleton_method(:process) { |sample, hz, _q| cutoffs << hz; sample }
    synth::Ladder.stub(:new, ladder) do
      synth.render_note!(Array.new(22050, 0.0), Array.new(22050, 0.0),
                         patch: :moog_bass, hz: 110.0, at: 0, held: 0.25)
    end
    assert_in_delta 220, cutoffs.first, 0.1
    assert_in_delta 2620, cutoffs.max, 2
    assert_in_delta 508, cutoffs.fetch((0.23 * synth::RATE).round), 1
    assert_in_delta 220, cutoffs.last, 0.1
  end

  def test_wave_shapes_stay_in_range
    Dilla::AnalogSynth::PATCHES.each_key do |patch|
      refute_nil patch
    end
    [:saw, :square, :triangle, :sine].each do |shape|
      100.times do
        v = Dilla::AnalogSynth.wave(shape, rand)
        assert v.between?(-1.0, 1.0), "#{shape} sample #{v} out of range"
      end
    end
  end

  def test_ladder_stays_bounded_and_finite
    ladder = Dilla::AnalogSynth::Ladder.new(rate: 44100)
    rng = Random.new(1)
    max = 0.0
    44100.times do
      sample = ladder.process(rng.rand * 2.0 - 1.0, 800.0, 0.9)
      assert sample.finite?, "ladder produced non-finite sample #{sample}"
      max = sample.abs if sample.abs > max
    end
    assert_operator max, :<, 100.0, "ladder blew up (max sample #{max})"
  end

  def test_ladder_self_oscillates_with_high_resonance
    ladder = Dilla::AnalogSynth::Ladder.new(rate: 44100)
    tail_max = 0.0
    44100.times do |i|
      sample = ladder.process(i.zero? ? 1.0 : 0.0, 440.0, 1.3)
      tail_max = sample.abs if i > 10_000 && sample.abs > tail_max
    end
    assert_operator tail_max, :>, 0.01, "high-resonance ladder did not self-oscillate"
  end

  def test_envelope_stays_in_bounds
    env = Dilla::AnalogSynth::Envelope.new(attack: 0.1, decay: 0.2, sustain: 0.5, release: 0.1)
    held = 1.0
    [0.0, 0.05, 0.15, 0.5, 1.0, 1.05, 1.5, 2.0].each do |t|
      v = env.at(t, held)
      assert v.between?(0.0, 1.0), "envelope at t=#{t} held=#{held} gave #{v}"
    end
    assert_equal 0.0, env.at(-1.0, held)
    assert_equal held + 0.1, env.total(held)
  end

  def test_render_moog_bass_wav
    dest = File.join(Dir.tmpdir, "dilla_analog_test.wav")
    skip "ffmpeg unavailable; the offline render writes through it" unless ffmpeg?
    notes = [
      { hz: 55.0, at: 0.0, held: 0.4, gain: 1.0 },
      { hz: 110.0, at: 0.45, held: 0.4, gain: 0.8 },
      { hz: 82.41, at: 0.9, held: 0.6, gain: 0.6 },
    ]
    path = Dilla::AnalogSynth.render!(notes, dest:, patch: :moog_bass, duration: 1.6, seed: 7)
    assert_equal dest, path
    assert File.file?(dest)
    left, right = decode_wav_stereo(dest)
    refute_empty left
    energy = (left + right).map(&:abs).max
    assert energy > 0.005, "rendered analog audio should not be silent (max |sample| = #{energy})"
  ensure
    FileUtils.rm_f(dest)
  end

  def test_render_note_into_buffers
    left = Array.new(4410, 0.0)
    right = Array.new(4410, 0.0)
    Dilla::AnalogSynth.render_note!(left, right, patch: :acid, hz: 110.0, at: 0.0, held: 0.1, gain: 1.0, seed: 3)
    peak = (left + right).map(&:abs).max
    assert peak > 0.0, "render_note! should fill the buffers"
    assert all_finite?(left) && all_finite?(right)
  end

  def all_finite?(samples)
    samples.all?(&:finite?)
  end

  def decode_wav_stereo(path)
    raw, _err, status = Studio::Subprocess.capture3(
      "ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", path,
      "-f", "f32le", "-ac", "2", "-ar", Dilla::AnalogSynth::RATE.to_s, "-",
      timeout: 300
    )
    return [[], []] unless status.success? && !raw.nil? && !raw.empty?
    samples = raw.unpack("e*")
    left = Array.new(samples.length / 2)
    right = Array.new(samples.length / 2)
    i = 0
    while i < left.length
      left[i] = samples[i * 2]
      right[i] = samples[(i * 2) + 1]
      i += 1
    end
    [left, right]
  end
end

class TestEnvelopeCurve < Minitest::Test
  def test_attack_starts_and_arrives_without_a_slope_step
    env = Dilla::AnalogSynth::Envelope.new(attack: 0.1, decay: 0.2, sustain: 0.5, release: 0.1)
    held = 1.0

    assert_in_delta 0.0, env.at(0.0, held), 1e-9
    assert_in_delta 0.5, env.at(0.05, held), 1e-9, "the midpoint of a smooth attack is still halfway"
    start_slope = (env.at(0.001, held) - env.at(0.0, held)) / 0.001
    end_slope = (env.at(0.099, held) - env.at(0.098, held)) / 0.001
    assert_operator start_slope, :<, 1.0, "the attack does not jump away from zero like a linear ramp (10/s)"
    assert_operator end_slope, :<, 2.0, "the attack arrives gently instead of cornering"
  end

  # A chord change releases the old note instead of cutting it: the tail
  # starts at the sustain level, falls without rising, and reaches silence at
  # the release time. A step at the start or end would be an audible click.
  def test_release_falls_to_silence_without_a_step
    env = Dilla::AnalogSynth::Envelope.new(attack: 0.1, decay: 0.2, sustain: 0.5, release: 0.2)
    held = 1.0

    assert_in_delta 0.5, env.at(held, held), 1e-9, "the tail starts at sustain"
    values = (0..20).map { |i| env.at(held + (i * 0.01), held) }
    assert_equal values.sort.reverse, values, "the tail never rises"
    assert_operator (env.at(held, held) - env.at(held + 0.001, held)).abs, :<, 0.01,
                    "the first sample does not step away from sustain"
    assert_in_delta 0.0, env.at(held + 0.2, held), 1e-9, "the tail ends at the release time"
    assert_in_delta 0.0, env.at(held + 0.3, held), 1e-9, "silence is held after the release"
  end

  def test_attack_is_monotone
    env = Dilla::AnalogSynth::Envelope.new(attack: 0.2, decay: 0.2, sustain: 0.5, release: 0.1)
    values = (0..20).map { |i| env.at(i * 0.01, 1.0) }
    assert_equal values.sort, values
  end
end
