# frozen_string_literal: true

# The comfort battery: the master limits instead of only normalising, the write
# dithers instead of truncating, the side channel folds its low end to the
# centre, and the plate is a Freeverb network rather than two combs. Each claim
# is measured here; whether any of it sounds better needs a person.
require_relative "../../repligen/test/minitest_helper"
require_relative "../dilla"
require "digest"
require "tmpdir"

class TestDillaComfort < Minitest::Test
  def stereo(left, right = left)
    mix = Dilla::Stereo.new(left.length)
    mix.l.replace(left.dup)
    mix.r.replace(right.dup)
    mix
  end

  def sine(hz, amp, seconds)
    n = (seconds * Dilla::SAMPLE_RATE).to_i
    Array.new(n) { |i| Math.sin(2.0 * Math::PI * hz * i / Dilla::SAMPLE_RATE) * amp }
  end

  def test_polyblep_removes_the_saw_wrap_discontinuity
    instrument = Dilla::Instruments.allocate
    step = 440.0 / Dilla::SAMPLE_RATE
    epsilon = step / 1_000.0
    naive = ->(phase) { 2.0 * phase - 1.0 }
    corrected = ->(phase) { naive.call(phase) - instrument.edge(phase, step) }

    naive_jump = (naive.call(1.0 - epsilon) - naive.call(epsilon)).abs
    corrected_jump = (corrected.call(1.0 - epsilon) - corrected.call(epsilon)).abs
    assert_operator naive_jump, :>, 1.99, "the comparison waveform must contain the alias-producing step"
    assert_operator corrected_jump, :<, 0.01, "PolyBLEP must round the wrap instead of preserving the step"
    assert_equal 0.0, instrument.edge(0.5, step), "samples away from an edge stay untouched"
  end

  def test_the_limiter_holds_the_ceiling_and_passes_quiet_material_untouched
    loud = stereo(sine(220.0, 1.8, 0.1))
    Dilla::Master.limit!(loud, ceiling: 0.9)
    assert_operator loud.l.map(&:abs).max, :<=, 0.9 + 1e-9
    assert_operator Dilla::Master.peak_db(loud), :<=, -0.9

    quiet = stereo(sine(220.0, 0.2, 0.05))
    before = quiet.l.dup
    Dilla::Master.limit!(quiet)
    assert_equal before, quiet.l, "below the ceiling the limiter must be a wire"
  end

  def test_the_limiter_pulls_the_window_and_not_only_the_single_peak
    samples = Array.new(4_410, 0.1)
    samples[2_205] = 1.6
    mix = stereo(samples)
    Dilla::Master.limit!(mix, ceiling: 0.9)
    assert_operator mix.l[2_205].abs, :<=, 0.9 + 1e-9
    assert_operator mix.l[2_100].abs, :<, 0.1,
                    "a lookahead brings the gain down before the spike arrives"
  end

  def test_limiter_releases_a_transient_without_pumping_the_later_programme
    samples = sine(220.0, 0.12, 1.0)
    100.times { |offset| samples[4_410 + offset] = 1.6 }
    mix = stereo(samples)
    Dilla::Master.limit!(mix, ceiling: 0.9, release_ms: 120.0)

    late = mix.l[(Dilla::SAMPLE_RATE * 0.8).to_i..]
    original = samples[(Dilla::SAMPLE_RATE * 0.8).to_i..]
    assert_in_delta original.map(&:abs).max, late.map(&:abs).max, 0.0001,
                    "the release must restore the unchanged programme hundreds of milliseconds later"
  end

  def test_dither_is_seeded_silence_stays_silent_and_error_stays_inside_one_lsb
    Dir.mktmpdir do |dir|
      mix = stereo(Array.new(200) { |i| i.even? ? 0.5 : -0.5 })
      first = Dilla::Wav.write_16bit(File.join(dir, "a.wav"), mix)
      second = Dilla::Wav.write_16bit(File.join(dir, "b.wav"), mix)
      assert_equal Digest::SHA256.file(first).hexdigest, Digest::SHA256.file(second).hexdigest,
                   "the dither generator is seeded, so a render stays reproducible"

      written = File.binread(first, nil, 44).unpack("s<*")
      expected = mix.l.flat_map { |v| [(v.clamp(-1.0, 1.0) * 32_767).round] * 2 }
      written.each_with_index do |sample, i|
        assert_operator (sample - expected[i]).abs, :<=, 1, "dither must stay inside one LSB"
      end

      silent = Dilla::Wav.write_16bit(File.join(dir, "s.wav"), stereo(Array.new(64, 0.0)))
      assert_equal "\x00".b * (64 * 4), File.binread(silent, nil, 44),
                   "a silent buffer must still write as silence"
    end
  end

  def test_mono_below_folds_the_low_side_to_the_centre_and_keeps_the_mid
    low = sine(40.0, 0.4, 1.0)
    mix = stereo(low.map { |v| 0.5 + v }, low.map { |v| 0.5 - v })
    before = (mix.l[44_000] - mix.r[44_000]).abs
    Dilla::Master.width!(mix, 1.0, mono_below: 110.0)
    after = (mix.l[44_000] - mix.r[44_000]).abs
    assert_operator after, :<, before * 0.5, "40 Hz belongs in the centre"
    assert_in_delta 0.5, (mix.l[44_000] + mix.r[44_000]) * 0.5, 0.05, "the mid survives"
  end

  def test_the_plate_is_freeverb_shaped_with_damped_combs
    mixer = Dilla::Mixer.new(1.0, {}, Random.new(3), bpm: 90.0)
    combs, _combs_r, aps, _aps_r, fb = mixer.reverb_networks(0.5)
    assert_equal 8, combs.length
    assert_equal 4, aps.length
    assert_operator fb, :>, 0.6
    assert(combs.all? { |comb| comb.key?(:damp) }, "every comb carries its own damper")
  end

  def test_the_plate_produces_a_decaying_tail_and_costs_far_less_than_realtime
    mixer = Dilla::Mixer.new(1.0, {}, Random.new(3), bpm: 90.0)
    mixer.bus(:melody).l[0] = 1.0
    mixer.bus(:melody).r[0] = 1.0
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    mixer.apply_reverb(:melody, :chords, 0.5, 0.6)
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started

    tail = mixer.bus(:chords).l
    early = tail[10_000..20_000].sum(&:abs)
    late = tail[35_000..44_000].sum(&:abs)
    assert_operator early, :>, 0.0, "an impulse must produce a tail"
    assert_operator late, :<, early, "the tail must decay"
    assert_operator elapsed, :<, 10.0, "one second of plate must not cost ten"
  end
def test_the_plate_carries_early_reflections_before_its_tail
  mixer = Dilla::Mixer.new(1.0, {}, Random.new(5), bpm: 90.0)
  mixer.bus(:melody).l[0] = 1.0
  mixer.bus(:melody).r[0] = 1.0
  mixer.apply_reverb(:melody, :chords, 0.5, 1.0)
  tail = mixer.bus(:chords).l
  Dilla::Plate::EARLY_TAPS_MS.each do |ms, _gain|
    idx = (ms / 1000.0 * Dilla::SAMPLE_RATE).round
    assert_operator tail[idx].abs, :>, 0.05, "the #{ms} ms tap must carry energy"
  end
end

def test_fades_skip_a_silent_tail_and_close_an_audible_one
  silent = stereo(Array.new(88_200, 0.3))
  (silent.l.length - 61_740...silent.l.length).each do |i|
    silent.l[i] = 0.0
    silent.r[i] = 0.0
  end
  Dilla::Master.fades!(silent, 0.02, 1.4)
  assert_in_delta 0.3, silent.l[20_000], 1e-12,
                  "a tail that already decayed must not be faded a second time"

  audible = stereo(Array.new(88_200, 0.3))
  Dilla::Master.fades!(audible, 0.02, 1.4)
  assert_in_delta 0.3, audible.l[20_000], 1e-9, "before the window the level is untouched"
  assert_operator audible.l[-1].abs, :<, 1e-9, "the last sample is closed"
  assert_operator audible.l[56_460].abs, :<, 0.3, "the fade is underway inside the window"
end
end
