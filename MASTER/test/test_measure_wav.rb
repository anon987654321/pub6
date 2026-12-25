# frozen_string_literal: true

require "minitest/autorun"
require_relative "helper"
require "json"
require "tmpdir"
require_relative "../tools/audio/measure_wav"

# The analyzer behind hear_drums must report what the bytes hold: level from the
# samples, band shares from where the energy sits, onsets from where it starts.
class TestMeasureWav < Minitest::Test
  RATE = 22_050

  def wav(samples, channels: 1)
    data = samples.pack("s<*")
    header = ["RIFF", 36 + data.bytesize, "WAVE", "fmt ", 16, 1, channels, RATE, RATE * 2 * channels, 2 * channels, 16, "data", data.bytesize]
    header.pack("a4Va4a4VvvVVvva4V") + data
  end

  def sine(hz, seconds, amplitude: 0.5)
    Array.new((RATE * seconds).to_i) { |i| (amplitude * 32_767 * Math.sin(2 * Math::PI * hz * i / RATE)).round }
  end

  def measure(samples, **options)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "a.wav")
      File.binwrite(path, wav(samples, **options))
      MeasureWav.measure(path, nil)
    end
  end

  def test_level_follows_the_amplitude
    result = measure(sine(1000, 1))
    assert_in_delta(-6.0, result["signal"]["peak_dbfs"], 0.1)
    assert_in_delta(-9.0, result["signal"]["rms_dbfs"], 0.1)
    assert_equal 0, result["signal"]["clipped_samples"]
    assert_in_delta 1.0, result["duration_s"], 0.001
  end

  def test_energy_lands_in_the_band_that_holds_the_tone
    assert_operator measure(sine(50, 1))["band_share"]["sub"], :>, 0.9
    assert_operator measure(sine(1000, 1))["band_share"]["mid"], :>, 0.9
    assert_operator measure(sine(8000, 1))["band_share"]["air"], :>, 0.9
  end

  def test_clicks_count_as_onsets_and_a_steady_tone_does_not
    clicks = Array.new(RATE * 2, 0)
    (1...8).each { |n| 40.times { |i| clicks[n * RATE / 4 + i] = (i.even? ? 20_000 : -20_000) } }
    assert_operator measure(clicks)["onsets_per_s"], :>=, 2.0
    assert_operator measure(sine(440, 2))["onsets_per_s"], :<=, 0.5
  end

  def test_stereo_mixes_to_mono_and_silence_reads_as_floor
    assert_in_delta(-9.0, measure(sine(1000, 1).flat_map { |v| [v, v] }, channels: 2)["signal"]["rms_dbfs"], 0.1)
    assert_equal(-120.0, measure(Array.new(RATE, 0))["signal"]["peak_dbfs"])
  end

  def test_a_file_that_is_not_wav_is_refused
    Dir.mktmpdir do |dir|
      path = File.join(dir, "x.wav")
      File.write(path, "not audio")
      assert_raises(ArgumentError) { MeasureWav.measure(path, nil) }
    end
  end
end
