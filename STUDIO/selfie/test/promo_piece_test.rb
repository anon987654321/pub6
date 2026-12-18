# frozen_string_literal: true

require "fileutils"
require "json"
require "open3"
require "tmpdir"
require_relative "../../repligen/test/minitest_helper"
require_relative "../promo_piece"

class TestPromoPiece < Minitest::Test
  # The piece only orchestrates: still, clips, cut. This stand-in records what
  # it was asked for and never talks to a provider.
  class FakeSeries
    attr_reader :asked, :rendered

    def initialize(still: nil, rendered: [])
      @still = still
      @rendered = rendered
      @asked = nil
      @run_count = 0
    end

    def latest_still = @still

    def run(count:)
      @run_count = count
      @rendered
    end

    attr_reader :run_count

    def film_piece(clips:, seconds:, still:)
      @asked = { clips:, seconds:, still: }
      ["/tmp/clip1.mp4", "/tmp/clip2.mp4"]
    end
  end

  def ffmpeg?
    @ffmpeg ||= Open3.capture2e("ffmpeg", "-version").last.success?
  rescue Errno::ENOENT
    false
  end

  def test_an_existing_still_is_reused_and_the_piece_is_cut_beside_it
    skip "ffmpeg is not on PATH" unless ffmpeg?

    Dir.mktmpdir do |dir|
      still = File.join(dir, "probe_selfie_01.jpg")
      clip = File.join(dir, "clip.mp4")
      audio = File.join(dir, "tone.wav")
      Open3.capture2e("ffmpeg", "-v", "error", "-y", "-f", "lavfi",
                      "-i", "color=c=navy:s=64x64", "-frames:v", "1", still)
      Open3.capture2e("ffmpeg", "-v", "error", "-y", "-f", "lavfi",
                      "-i", "testsrc=size=64x64:rate=30:duration=3", "-pix_fmt", "yuv420p", clip)
      Open3.capture2e("ffmpeg", "-v", "error", "-y", "-f", "lavfi",
                      "-i", "sine=frequency=220:duration=8", audio)

      series = FakeSeries.new(still:)
      series.define_singleton_method(:film_piece) do |clips:, seconds:, still:|
        @asked = { clips:, seconds:, still: }
        [clip, clip]
      end

      out = Studio::Visual::PromoPiece.new(subject: "probe", audio:, series:).run(clips: 2, seconds: 2)

      assert_equal File.join(dir, "probe_promo.mp4"), out
      assert File.file?(out)
      assert_equal({ clips: 2, seconds: 2, still: }, series.asked)
      sidecar = JSON.parse(File.read(File.join(dir, "probe_promo.promo.json")))
      assert_equal 2, sidecar.fetch("clip_count")
      assert_in_delta 3.0, sidecar.fetch("duration_seconds"), 1e-9
    end
  end

  # The bed is local and free to check; a still is a paid render. Check the
  # cheap input first so a missing soundtrack never costs a render.
  def test_a_missing_bed_is_refused_before_a_still_is_rendered
    series = FakeSeries.new(still: nil, rendered: ["/tmp/probe_selfie_01.jpg"])

    error = assert_raises(ArgumentError) do
      Studio::Visual::PromoPiece.new(subject: "probe", audio: "/tmp/none.wav", series:).run
    end

    assert_equal 0, series.run_count, "the series must not be asked for a still"
    assert_match(/audio not found/, error.message)
    assert_match(%r{STUDIO/dilla/dilla\.wav}, error.message)
  end

  def test_a_subject_without_a_still_renders_one_first
    Dir.mktmpdir do |dir|
      audio = File.join(dir, "tone.wav")
      Open3.capture2e("ffmpeg", "-v", "error", "-y", "-f", "lavfi",
                      "-i", "sine=frequency=220:duration=2", audio) if ffmpeg?
      FileUtils.touch(audio) unless File.file?(audio)
      rendered = File.join(dir, "probe_selfie_01.jpg")
      series = FakeSeries.new(still: nil, rendered: [rendered])
      series.define_singleton_method(:film_piece) do |clips:, seconds:, still:|
        @asked = { clips:, seconds:, still: }
        raise "stop after the still"
      end

      error = assert_raises(RuntimeError) do
        Studio::Visual::PromoPiece.new(subject: "probe", audio:, series:).run
      end

      assert_equal "stop after the still", error.message
      assert_equal 1, series.run_count
      assert_equal rendered, series.asked.fetch(:still)
    end
  end

  def test_a_subject_with_nothing_to_show_is_refused
    Dir.mktmpdir do |dir|
      audio = File.join(dir, "tone.wav")
      FileUtils.touch(audio)
      series = FakeSeries.new(still: nil, rendered: [])

      error = assert_raises(RuntimeError) do
        Studio::Visual::PromoPiece.new(subject: "probe", audio:, series:).run
      end

      assert_match(/no developed still/, error.message)
    end
  end

  # Motion is the expensive half. A second run on the same still reuses the
  # clips instead of filming them again.
  def test_a_second_run_reuses_the_filmed_clips
    skip "ffmpeg is not on PATH" unless ffmpeg?

    Dir.mktmpdir do |dir|
      still = File.join(dir, "probe_selfie_01.jpg")
      audio = File.join(dir, "tone.wav")
      Open3.capture2e("ffmpeg", "-v", "error", "-y", "-f", "lavfi",
                      "-i", "color=c=navy:s=64x64", "-frames:v", "1", still)
      Open3.capture2e("ffmpeg", "-v", "error", "-y", "-f", "lavfi",
                      "-i", "sine=frequency=220:duration=8", audio)

      calls = []
      series = FakeSeries.new(still:)
      series.define_singleton_method(:film_piece) do |clips:, seconds:, still:|
        calls << seconds
        Array.new(clips) do |index|
          path = File.join(File.dirname(still), "clip_#{calls.length}_#{index}.mp4")
          Open3.capture2e("ffmpeg", "-v", "error", "-y", "-f", "lavfi",
                          "-i", "testsrc=size=64x64:rate=30:duration=#{seconds}", "-pix_fmt", "yuv420p", path)
          path
        end
      end

      piece = Studio::Visual::PromoPiece.new(subject: "probe", audio:, series:)
      piece.run(clips: 2, seconds: 2)
      piece.run(clips: 2, seconds: 2)

      assert_equal 1, calls.length, "the second run must not film again"
      assert File.file?(File.join(dir, "probe_promo.mp4"))
    end
  end
end
