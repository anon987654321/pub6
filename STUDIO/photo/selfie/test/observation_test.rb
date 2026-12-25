# frozen_string_literal: true

require_relative "../../../repligen/test/minitest_helper"
require_relative "../review_gate"
require_relative "png_fixture"
require "fileutils"
require "tmpdir"

class ObservationTest < Minitest::Test
  def setup
    @dir = Dir.mktmpdir("studio-observation-test-")
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def test_a_modelled_frame_measures_hierarchy_and_counterpoint
    # Dark ground on the left, lit subject on the right: a composed frame.
    pixels = Array.new(16) do |row|
      Array.new(16) do |column|
        value = column >= 8 ? 200 : 25
        value = [value - 12, 0].max if row >= 12
        [value, value, value]
      end.flatten
    end
    path = Studio::Lora::TestPng.write(File.join(@dir, "composed.png"), 16, 16, pixels)

    result = Studio::Visual::Observation.read(path)

    assert_equal "png", result.format
    assert_equal 16, result.width
    assert_equal 16, result.height
    assert result.measurable?
    assert_operator result.metrics.fetch("hierarchy"), :>, 0.5, "a lit subject separates from dark ground"
    assert_operator result.metrics.fetch("counterpoint"), :>, 0.1, "mass sits on one side"
    assert_equal 0.0, result.metrics.fetch("clipping")
    refute result.metrics.key?("specular_spread"), "no highlight above the floor, no specular reading"
  end

  def test_a_flat_frame_measures_zero_and_names_no_framing
    pixels = Array.new(16) { Array.new(48, 128) }
    path = Studio::Lora::TestPng.write(File.join(@dir, "flat.png"), 16, 16, pixels)

    result = Studio::Visual::Observation.read(path)

    assert_equal 0.0, result.metrics.fetch("texture")
    assert_equal 0.0, result.metrics.fetch("tonal_range")
    assert_equal 0.0, result.metrics.fetch("counterpoint")
    assert_equal 1.0, result.metrics.fetch("negative_space")
    refute result.metrics.key?("framing_offset"), "a gradient-less frame has no composition centroid"
  end

  def test_blown_highlights_clip_and_a_lit_subject_reads_speculars
    pixels = Array.new(16) { Array.new(48, 255) }
    path = Studio::Lora::TestPng.write(File.join(@dir, "clipped.png"), 16, 16, pixels)

    result = Studio::Visual::Observation.read(path)

    assert_equal 100.0, result.metrics.fetch("clipping")
    assert result.metrics.key?("specular_spread"), "an all-highlight frame carries a specular reading"
  end

  def test_positive_and_negative_fixtures_bind_to_their_bytes
    pixels = Array.new(8) { Array.new(24, 64) }
    positive = Studio::Lora::TestPng.write(File.join(@dir, "positive.png"), 8, 8, pixels)
    negative = File.join(@dir, "negative.png")
    bytes = File.binread(positive)
    # One flipped byte inside the compressed IDAT data breaks the decode.
    bytes.setbyte(8 + 25 + 12 + 3, bytes.getbyte(8 + 25 + 12 + 3) ^ 0xFF)
    File.binwrite(negative, bytes)

    good = Studio::Visual::Observation.read(positive)
    bad = Studio::Visual::Observation.read(negative)

    assert_match(/\A[0-9a-f]{64}\z/, good.sha256)
    assert_match(/\A[0-9a-f]{64}\z/, bad.sha256)
    refute_equal good.sha256, bad.sha256, "one corrupted byte changes the bound"
    assert good.measurable?
    refute bad.measurable?
    assert_includes bad.reason, "decode"
  end

  def test_up_filtered_rows_decode_to_the_unfiltered_reading
    pixels = Array.new(12) do |row|
      Array.new(12) do |column|
        value = ((row * 7 + column * 13) % 251)
        [value, value, value]
      end.flatten
    end
    plain = Studio::Lora::TestPng.write(File.join(@dir, "plain.png"), 12, 12, pixels)
    up = Studio::Lora::TestPng.write(File.join(@dir, "up.png"), 12, 12, pixels, filter: 2)

    first = Studio::Visual::Observation.read(plain)
    second = Studio::Visual::Observation.read(up)

    assert_equal first.metrics, second.metrics, "filtering is transport, not content"
    assert_equal first.to_h.fetch("metrics_sha256"), second.to_h.fetch("metrics_sha256")
  end

  def test_jpeg_and_unknown_bytes_stay_hash_bound_without_metrics
    jpeg = File.join(@dir, "probe.jpg")
    app0 = "\xFF\xE0" + [16].pack("n") + "JFIF\0" + "\x01\x01\x00\x00\x01\x00\x01\x00\x00"
    sof0 = "\xFF\xC0" + [11].pack("n") + "\x08" + [32].pack("n") + [24].pack("n") + "\x01\x01\x11\x00"
    File.binwrite(jpeg, "\xFF\xD8" + app0 + sof0 + "\xFF\xD9")
    junk = File.join(@dir, "junk.bin")
    File.binwrite(junk, "not an image")

    image = Studio::Visual::Observation.read(jpeg)
    unknown = Studio::Visual::Observation.read(junk)

    assert_equal [24, 32], [image.width, image.height], "SOF0 carries width then height"
    refute image.measurable?
    assert_includes image.reason, "jpeg"
    refute unknown.measurable?
    assert_match(/\A[0-9a-f]{64}\z/, unknown.sha256)
  end

  def test_oversized_frames_refuse_the_decode_budget
    pixels = Array.new(8193) { [10, 10, 10] }
    path = Studio::Lora::TestPng.write(File.join(@dir, "huge.png"), 1, 8193, pixels)

    result = Studio::Visual::Observation.read(path)

    assert_equal 8193, result.height
    refute result.measurable?
    assert_includes result.reason, "bounded decode budget"
  end

  def test_vision_only_dimensions_are_named_never_measured
    assert_equal %w[gesture gaze lighting optics individuality],
                 Studio::Visual::Observation::VISION_ONLY
  end
end
