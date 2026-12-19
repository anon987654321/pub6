# frozen_string_literal: true

require "fileutils"
require "tmpdir"

require_relative "../../repligen/test/minitest_helper"
require_relative "../lib/sample_ops"

class TestMeasure < Minitest::Test
  SAMPLE_RATE = 44_100
  DURATION_SECONDS = 2

  def setup
    @dir = Dir.mktmpdir("dilla_measure_test")
  end

  def teardown
    FileUtils.remove_entry(@dir) if File.exist?(@dir)
  end

  def ffmpeg_available?
    system("ffmpeg", "-version", out: IO::NULL, err: IO::NULL)
  end

  # Both fixtures are generated with ffmpeg so the tests exercise the same
  # measurement path they assert on. If ffmpeg is missing the whole file skips
  # with a clear message instead of failing on a missing binary.
  def fixtures
    @fixtures ||= begin
      unless ffmpeg_available?
        skip "ffmpeg is required to generate the 220 Hz sine and noise WAVs"
      end

      sine = File.join(@dir, "sine_220.wav")
      ok = system("ffmpeg", "-v", "error", "-y",
                  "-f", "lavfi",
                  "-i", "sine=frequency=220:duration=#{DURATION_SECONDS}:sample_rate=#{SAMPLE_RATE}",
                  "-af", "volume=0.5",
                  "-ac", "2",
                  sine,
                  out: IO::NULL, err: IO::NULL)
      skip "ffmpeg failed to generate the 220 Hz sine WAV" unless ok

      noise = File.join(@dir, "noise.wav")
      ok = system("ffmpeg", "-v", "error", "-y",
                  "-f", "lavfi",
                  "-i", "anoisesrc=color=pink:amplitude=0.3:duration=#{DURATION_SECONDS}:sample_rate=#{SAMPLE_RATE}",
                  "-ac", "2",
                  noise,
                  out: IO::NULL, err: IO::NULL)
      skip "ffmpeg failed to generate the noise WAV" unless ok

      [sine, noise]
    end
  end

  def copy_with_gain(source, gain, name)
    dest = File.join(@dir, name)
    ok = system("ffmpeg", "-v", "error", "-y", "-i", source,
                "-af", "volume=#{gain}", "-c:a", "pcm_s16le", dest,
                out: IO::NULL, err: IO::NULL)
    assert ok, "ffmpeg failed to create the #{gain} copy"
    dest
  end

  def test_measure_returns_numeric_keys_for_sine_and_noise
    sine, noise = fixtures
    [sine, noise].each do |path|
      m = Dilla::MixScore.measure(path)
      assert_equal 6, m.size, "measure must return exactly six values for #{File.basename(path)}"
      %i[kick_vs_mid lufs lra sub_vs_mid cymbal_crest tilt].each do |key|
        assert m.key?(key), "missing #{key} for #{File.basename(path)}"
        assert_kind_of Numeric, m[key], "#{key} must be numeric for #{File.basename(path)}"
      end
      assert_operator m[:lufs], :<, 0, "a normal file must measure below 0 LUFS"
    end
  end

  def test_report_prints_and_returns_boolean
    sine, = fixtures
    result = nil
    out, _err = capture_io { result = Dilla::MixScore.report(sine) }

    assert_includes [true, false], result, "report must return a boolean"
    assert_includes out, File.basename(sine)
    assert_includes out, "kick_vs_mid"
    assert_includes out, "lufs"
  end

  def test_report_missing_file_prints_and_returns_false
    missing = File.join(@dir, "does_not_exist.wav")
    result = nil
    _out, err = capture_io { result = Dilla::MixScore.report(missing) }

    assert_equal false, result
    assert_includes err, "no such file"
  end

  def test_report_returns_true_when_all_measures_are_in_range
    sine, = fixtures
    rows = Dilla::MixScore.score(sine).map do |key, value, _miss, spec|
      [key, value, 0.0, spec]
    end

    result = nil
    out, _err = capture_io do
      Dilla::MixScore.stub(:score, rows) do
        result = Dilla::MixScore.report(sine)
      end
    end

    assert_equal true, result
    assert_includes out, "in range on all 6 measures"
  end

  def test_null_residual_volume_one_is_near_floor
    sine, = fixtures
    one = copy_with_gain(sine, "1.0", "volume_1.wav")
    residual = Dilla::VerifyFx.null_residual_db(sine, one)

    refute_nil residual, "null_residual_db must return a number for a volume=1 copy"
    assert_operator residual, :<, -50.0,
                    "a volume=1 copy should null to the 16-bit floor (< -50 dB), got #{residual} dB"
  end

  def test_null_residual_volume_two_is_clearly_higher
    sine, = fixtures
    two = copy_with_gain(sine, "2.0", "volume_2.wav")
    residual = Dilla::VerifyFx.null_residual_db(sine, two)

    refute_nil residual, "null_residual_db must return a number for a volume=2 copy"
    assert_operator residual, :>, -50.0,
                    "a volume=2 copy must be clearly higher than the null floor (> -50 dB), got #{residual} dB"

    one = copy_with_gain(sine, "1.0", "volume_1_compare.wav")
    one_residual = Dilla::VerifyFx.null_residual_db(sine, one)
    assert_operator residual, :>, one_residual + 10.0,
                    "volume=2 must be clearly higher than the volume=1 null " \
                    "(#{residual} vs #{one_residual} dB)"
  end

  def test_null_test_detects_transparent_and_changed
    sine, = fixtures
    opened, residual = Dilla::VerifyFx.null_test(sine, "anull", @dir)
    assert opened, "anull should open"
    refute_nil residual, "anull should produce a residual"
    assert_operator residual, :<=, Dilla::VerifyFx::NULL_FLOOR_DB,
                    "anull should be transparent (residual <= floor " \
                    "#{Dilla::VerifyFx::NULL_FLOOR_DB} dB), got #{residual} dB"

    opened_changed, residual_changed = Dilla::VerifyFx.null_test(sine, "volume=2", @dir)
    assert opened_changed, "volume=2 should open"
    refute_nil residual_changed, "volume=2 should produce a residual"
    assert_operator residual_changed, :>, Dilla::VerifyFx::NULL_FLOOR_DB,
                    "volume=2 should change the signal (residual > floor), " \
                    "got #{residual_changed} dB"
    refute File.exist?(File.join(@dir, "vfx_null.wav")),
           "null_test should clean up its temporary file"
  end

  def test_verify_runs_core_checks_without_dilla
    _sine, = fixtures
    result = nil
    out, _err = capture_io { result = Dilla::VerifyFx.verify!(@dir) }

    assert_equal true, result, "standalone verify! should pass the seven core checks"
    assert_includes out, "all 7 stages verified"
    ["bus saturation", "cymbal dirt", "master tilt", "mono bass",
     "loop delay", "vibrato", "sample FM"].each do |name|
      assert_includes out, name
    end
  end
end