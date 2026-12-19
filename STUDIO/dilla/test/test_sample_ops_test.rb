# frozen_string_literal: true

require_relative "../../repligen/test/minitest_helper"
require_relative "../lib/sample_ops"
require "fileutils"
require "tmpdir"
require "open3"

class TestSampleOps < Minitest::Test
  FFMPEG = "ffmpeg"
  FFPROBE = "ffprobe"
  DURATION_TOL = 0.15

  def self.ffmpeg_available?
    system(FFMPEG, "-version", out: File::NULL, err: File::NULL)
  end

  def ffmpeg_available?
    self.class.ffmpeg_available?
  end

  def probe_duration(path)
    out, _err, st = Open3.capture3(
      FFPROBE, "-v", "error", "-show_entries", "format=duration",
      "-of", "csv=p=0", path
    )
    return 0.0 unless st.success?
    out.to_f
  end

  def make_sine(path, seconds: 3.0, hz: 440.0, rate: 44_100, channels: 2)
    system(
      FFMPEG, "-y", "-v", "error", "-f", "lavfi",
      "-i", "sine=frequency=#{hz}:duration=#{seconds}:sample_rate=#{rate}",
      "-ac", channels.to_s, path, out: File::NULL, err: File::NULL
    )
  end

  def setup
    skip "ffmpeg is not available; skipping SampleOps tests" unless ffmpeg_available?
    @dir = Dir.mktmpdir("sample_ops_test")
    @src = File.join(@dir, "src.wav")
    make_sine(@src, seconds: 3.0)
  end

  def teardown
    FileUtils.rm_rf(@dir) if @dir
  end

  def dest(name)
    File.join(@dir, name)
  end

  def test_crop_returns_dest_and_requested_duration
    out = dest("crop.wav")
    result = Dilla::SampleOps.crop(@src, out, 0.5, 2.0)
    assert_equal out, result
    assert File.file?(out)
    assert_in_delta 2.0, probe_duration(out), DURATION_TOL
  end

  def test_crop_from_0_5_to_2_0_changes_content
    a = dest("a.wav")
    b = dest("b.wav")
    Dilla::SampleOps.crop(@src, a, 0.5, 2.0)
    Dilla::SampleOps.crop(@src, b, 0.0, 1.5)
    assert_in_delta 2.0, probe_duration(a), DURATION_TOL
    assert_in_delta 1.5, probe_duration(b), DURATION_TOL
    refute_equal File.binread(a), File.binread(b)
  end

  def test_crop_zero_length_runs_to_end
    out = dest("crop_end.wav")
    Dilla::SampleOps.crop(@src, out, 0.5, 0)
    assert_in_delta 2.5, probe_duration(out), DURATION_TOL
  end

  def test_crop_length_nil_runs_to_end
    out = dest("crop_nil.wav")
    Dilla::SampleOps.crop(@src, out, 0.5, nil)
    assert_in_delta 2.5, probe_duration(out), DURATION_TOL
  end

  def test_crop_rejects_bad_inputs
    assert_raises(ArgumentError) { Dilla::SampleOps.crop(nil, dest("x.wav"), 0, 1) }
    assert_raises(ArgumentError) { Dilla::SampleOps.crop("", dest("x.wav"), 0, 1) }
    assert_raises(ArgumentError) { Dilla::SampleOps.crop("/nonexistent.wav", dest("x.wav"), 0, 1) }
    assert_raises(ArgumentError) { Dilla::SampleOps.crop(@src, dest("x.wav"), -1, 1) }
    assert_raises(ArgumentError) { Dilla::SampleOps.crop(@src, dest("x.wav"), 0, -1) }
  end

  def test_crop_rejects_symlink
    link = dest("link.wav")
    File.symlink(@src, link)
    assert_raises(ArgumentError) { Dilla::SampleOps.crop(link, dest("out.wav"), 0, 1) }
  end

  def test_loop_up_duration_matches_bars_bpm
    out = dest("loop.wav")
    ret, info = Dilla::SampleOps.loop_up(@src, out, bars: 4, bpm: 90)
    assert_equal out, ret
    expected = 4 * 4 * 60.0 / 90
    assert_in_delta expected, probe_duration(out), DURATION_TOL
    assert_in_delta expected, info[:duration_s], DURATION_TOL
    assert_equal 4, info[:bars]
    assert_equal 90, info[:bpm]
    assert info[:samples].is_a?(Integer) && info[:samples].positive?
  end

  def test_loop_up_is_exact_to_the_frame
    out = dest("loop2.wav")
    Dilla::SampleOps.loop_up(@src, out, bars: 2, bpm: 120, crossfade_ms: 10)
    expected = 2 * 4 * 60.0 / 120
    assert_in_delta expected, probe_duration(out), 0.05
  end

  def test_loop_up_rejects_bad_inputs
    assert_raises(ArgumentError) { Dilla::SampleOps.loop_up(@src, dest("x.wav"), bars: 0, bpm: 90) }
    assert_raises(ArgumentError) { Dilla::SampleOps.loop_up(@src, dest("x.wav"), bars: 4, bpm: 0) }
    assert_raises(ArgumentError) { Dilla::SampleOps.loop_up(nil, dest("x.wav"), bars: 4, bpm: 90) }
  end

  def test_demux_raises_on_missing_input_without_download
    missing = dest("does_not_exist.wav")
    err = assert_raises(StandardError) do
      Dilla::Demux.separate(missing, @dir)
    end
    assert_match(/not found|input/i, err.message)
    refute File.exist?(missing)
  end

  def test_demux_runs_only_when_requested
    return skip "set SAMPLE_OPS_RUN_DEMUX=1 to run demucs" unless ENV["SAMPLE_OPS_RUN_DEMUX"]

    out_dir = dest("demux")
    result = Dilla::Demux.separate(@src, out_dir, model: "htdemucs", shifts: 1, overlap: 0.25)
    assert result.is_a?(Hash)
    refute_empty result
    assert result.values.any? { |p| File.file?(p) }
  end
end
