# frozen_string_literal: true

# The loudness battery: the delivery stage measures a K-weighted gated
# estimate and steers hot renders back toward the genre's reference. Both
# halves of that claim get counted arithmetic here, because a master that
# quietly bricks everything into the red is no master.
require_relative "../../repligen/test/minitest_helper"
require_relative "../dilla"

class TestDillaLoudness < Minitest::Test
  def mix_of(sine_hz, amplitude, seconds)
    n = (seconds * Dilla::SAMPLE_RATE).to_i
    m = Dilla::Stereo.new(n)
    phase = 0.0
    i = 0
    while i < n
      v = amplitude * Math.sin(2.0 * Math::PI * sine_hz * i / Dilla::SAMPLE_RATE)
      m.l[i] = m.r[i] = v
      i += 1
    end
    m
  end

  # DILLA rig key delivery_lufs: the estimator is K-weighted (high shelf plus
  # 38 Hz high-pass) then gated, and it is measured in dB — halving the
  # amplitude must pull the number down by 6 dB.
  def test_lufs_estimate_drops_six_db_when_amplitude_halves
    loud = Dilla::Master.lufs_estimate(mix_of(440.0, 0.8, 2.0))
    quiet = Dilla::Master.lufs_estimate(mix_of(440.0, 0.4, 2.0))

    assert_in_delta(-6.02, quiet - loud, 0.4,
                    "dB is logarithmic: half the amplitude is minus 6 dB")
    assert_operator quiet, :<, loud, "the quieter mix must measure quieter"
  end

  # The gate keeps the bed: a mix that is mostly inaudible must still read at
  # the level of its audible blocks, inaudible blocks must not drag it down.
  def test_the_gated_estimate_ignores_the_silent_bed
    hot = mix_of(440.0, 0.8, 2.0)
    n = hot.l.length
    bed_start = (n * 0.8).to_i
    i = bed_start
    while i < n
      hot.l[i] = hot.r[i] = 3.0e-6
      i += 1
    end
    clean = mix_of(440.0, 0.8, 2.0)

    hot_lufs = Dilla::Master.lufs_estimate(hot)
    clean_lufs = Dilla::Master.lufs_estimate(clean)
    assert_in_delta 0.8, hot_lufs - clean_lufs, 1.0,
                    "an inaudible bed must not drag the gate's measure down"
  end

  # The steer is a ceiling, not a floor: a hot render is trimmed to the
  # reference, a quiet render comes back exactly as it was.
  def test_steer_to_reference_pulls_a_hot_render_and_leaves_a_quiet_one
    hot = mix_of(440.0, 0.9, 2.0)
    Dilla::Master.saturate!(hot, 1.4)
    before = Dilla::Master.lufs_estimate(hot)
    assert_operator before, :>, -9.5, "the fixture must actually be hot"

    steered = Dilla::Master.steer_to_reference!(hot)
    assert_in_delta -9.5, steered, 0.6,
                    "a hot render is pulled back to the genre reference"
    assert_operator hot.l.map(&:abs).max, :<, 1.0, "the trimmed mix stays inside the rail"

    quiet = mix_of(440.0, 0.2, 2.0)
    quiet_lufs = Dilla::Master.lufs_estimate(quiet)
    assert_operator quiet_lufs, :<=, -9.5, "the fixture must actually be quiet"
    assert_equal Dilla::Master.steer_to_reference!(quiet).round(2), quiet_lufs.round(2),
                 "a quiet render is not inflated back up to the reference"
  end

  # Saturate and Sonitex are nonlinear stages: on asymmetric material they
  # bend the waveform back toward DC, and a DC blocker placed only before
  # them cannot help. The render chain must block again after the last
  # nonlinear stage, or every render ships a standing offset that eats
  # headroom and thumps on playback transitions.
  def test_saturation_reintroduces_dc_and_the_final_block_removes_it
    biased = mix_of(110.0, 0.5, 1.0)
    biased.l.each_index { |i| biased.l[i] += 0.1; biased.r[i] += 0.1 }

    shaped = Dilla::Stereo.new(biased.l.length)
    shaped.l.replace(biased.l)
    shaped.r.replace(biased.r)
    Dilla::Master.saturate!(shaped, 1.08)
    shaped_mean = shaped.l.sum / shaped.l.length
    assert_operator shaped_mean.abs, :>, 1.0 / 4096,
                    "saturation on asymmetric material must measurably reintroduce DC"

    blocked = Dilla::Stereo.new(shaped.l.length)
    blocked.l.replace(shaped.l)
    blocked.r.replace(shaped.r)
    Dilla::Master.dc_block!(blocked)
    blocked_mean = blocked.l.sum / blocked.l.length
    # The one-pole block converges far past audibility; what remains is
    # float accumulation across the recursion, so the bound is 8 LSB of
    # 16-bit and a hundred-fold cut of what saturation produced.
    assert_in_delta 0.0, blocked_mean, 8.0 / 32768,
                    "the final DC block must leave the buffer offset-free to 16-bit dust"
    assert_operator blocked_mean.abs, :<, shaped_mean.abs / 100,
                    "the block must remove the saturation-introduced offset by two orders"
  end
  def test_mid_side_width_preserves_mid_and_increases_side
    mix = Dilla::Stereo.new(2)
    mix.l.replace([0.6, 0.2])
    mix.r.replace([0.2, 0.0])
    Dilla::Master.width!(mix, 1.5)
    assert_in_delta 0.4, (mix.l[0] + mix.r[0]) * 0.5, 1e-9
    assert_in_delta 0.1, (mix.l[1] + mix.r[1]) * 0.5, 1e-9
    assert_in_delta 0.30, (mix.l[0] - mix.r[0]) * 0.5, 1e-9
    assert_in_delta 0.15, (mix.l[1] - mix.r[1]) * 0.5, 1e-9
  end

  def test_air_preserves_silence_and_finite_output
    mix = Dilla::Stereo.new(128)
    Dilla::Master.air!(mix)
    assert mix.l.all?(&:zero?)
    assert mix.r.all?(&:zero?)
    mix.l.replace(Array.new(128) { |i| i.even? ? 0.25 : -0.25 })
    original = mix.l.dup
    Dilla::Master.air!(mix)
    assert mix.l.all?(&:finite?)
    assert_operator mix.l.sum { |sample| sample.abs }, :>, original.sum { |sample| sample.abs }
  end

  def rms_of(mix)
    Math.sqrt(mix.l.sum { |sample| sample * sample } / mix.l.length)
  end

  def test_low_shelf_lifts_the_sub_more_than_the_midrange
    sub = mix_of(55.0, 0.2, 2.0)
    mid = mix_of(1_000.0, 0.2, 2.0)
    before_sub = rms_of(sub)
    before_mid = rms_of(mid)

    Dilla::Master.low_shelf!(sub, 6.0, hz: 55.0)
    Dilla::Master.low_shelf!(mid, 6.0, hz: 55.0)

    assert_operator rms_of(sub) / before_sub, :>, 1.3,
                    "a 55 Hz shelf must lift the sub"
    assert_in_delta 1.0, rms_of(mid) / before_mid, 0.08,
                    "the same shelf must leave 1 kHz nearly alone"
  end

  def test_peaking_cuts_the_center_and_leaves_the_fundamental
    center = mix_of(180.0, 0.2, 2.0)
    low = mix_of(55.0, 0.2, 2.0)
    high = mix_of(1_000.0, 0.2, 2.0)
    before_center = rms_of(center)
    before_low = rms_of(low)
    before_high = rms_of(high)

    Dilla::Master.peaking!(center, 180.0, -6.0, q: 0.9)
    Dilla::Master.peaking!(low, 180.0, -6.0, q: 0.9)
    Dilla::Master.peaking!(high, 180.0, -6.0, q: 0.9)

    assert_operator rms_of(center) / before_center, :<, 0.75,
                    "a -6 dB peak must cut 180 Hz"
    assert_operator rms_of(low) / before_low, :>, 0.9,
                    "the bass fundamental must survive the dip"
    assert_operator rms_of(high) / before_high, :>, 0.9,
                    "the chord body must survive the dip"
  end

  def test_morph_lifts_presence_and_softens_the_top
    presence = mix_of(2_330.0, 0.2, 2.0)
    top = mix_of(8_000.0, 0.2, 2.0)
    before_presence = rms_of(presence)
    before_top = rms_of(top)

    Dilla::Master.morph!(presence, 0.55)
    Dilla::Master.morph!(top, 0.55)

    assert_operator rms_of(presence) / before_presence, :>, 1.05,
                    "morph must lift the presence band"
    assert_operator rms_of(top) / before_top, :<, 0.95,
                    "morph must soften the top"
  end

  def test_notch_cuts_hum_and_leaves_the_kick
    hum = mix_of(50.0, 0.2, 2.0)
    kick = mix_of(55.0, 0.2, 2.0)
    before_hum = rms_of(hum)
    before_kick = rms_of(kick)

    Dilla::Master.notch!(hum, 50.0, q: 12.0, amount: 0.12)
    Dilla::Master.notch!(kick, 50.0, q: 12.0, amount: 0.12)

    assert_operator rms_of(hum) / before_hum, :<, 0.95,
                    "the 50 Hz notch must trim hum"
    assert_operator rms_of(kick) / before_kick, :>, 0.98,
                    "the 55 Hz kick must survive the notch"
  end

  def test_space_adds_a_tail_and_preserves_silence
    impulse = Dilla::Stereo.new(8_192)
    impulse.l[0] = 0.5
    impulse.r[0] = 0.5
    Dilla::Master.space!(impulse, 0.6)
    assert impulse.l.all?(&:finite?)
    assert_operator impulse.l[1_000..].sum(&:abs), :>, 0.0,
                    "the plate must leave a tail behind the dry hit"

    silence = Dilla::Stereo.new(512)
    Dilla::Master.space!(silence, 0.6)
    assert silence.l.all?(&:zero?)
    assert silence.r.all?(&:zero?)
  end

  def test_master_eq_preserves_silence
    mix = Dilla::Stereo.new(128)
    Dilla::Master.low_shelf!(mix, 6.0)
    Dilla::Master.peaking!(mix, 180.0, -6.0)
    Dilla::Master.morph!(mix, 0.55)
    Dilla::Master.notch!(mix, 50.0, q: 12.0, amount: 0.12)
    assert mix.l.all?(&:zero?)
    assert mix.r.all?(&:zero?)
  end
end
