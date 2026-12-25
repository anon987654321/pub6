# frozen_string_literal: true

begin
  require "vips"
  POSTPRO_VIPS_OK = true
rescue LoadError
  POSTPRO_VIPS_OK = false
end
require_relative "../../../repligen/test/minitest_helper"
require_relative "../lib/quality_analyzer"
require_relative "../lib/spectral"
require_relative "../lib/effects"
require_relative "../lib/spectral"
require_relative "../lib/grade_step"
require_relative "../lib/contact_sheet"
require_relative "../depth" if POSTPRO_VIPS_OK

class TestPostproQualityAnalyzer < Minitest::Test

  # ruby-vips binds the system libvips at require time; without the
  # library (a stripped checkout with no root to install it) the whole
  # file skips as a named dependency, matching test_ruby_select's guard.
  def setup
    skip "system libvips absent - ruby-vips cannot bind; install libvips to run postpro" unless POSTPRO_VIPS_OK
  end
  def report_pixel(red, green, blue)
    image = Vips::Image.new_from_memory_copy(
      [red, green, blue].pack("C*"), 1, 1, 3, :uchar
    ).copy(interpretation: :srgb)
    Postpro::QualityAnalyzer.report_image(image)
  end

  def test_disabled_depth_never_reads_cached_estimates
    original = ENV["POSTPRO_DEPTH"]
    ENV["POSTPRO_DEPTH"] = "0"
    Postpro::Depth.stub(:read_cache, ->(*) { flunk "disabled depth read its cache" }) do
      Postpro::Depth.stub(:tensor, ->(*) { flunk "disabled depth prepared an input" }) do
        assert_nil Postpro::Depth.near(nil)
      end
    end
  ensure
    ENV["POSTPRO_DEPTH"] = original
  end

  def test_depth_cache_key_binds_model_and_exact_input
    first = Postpro::Depth.stub(:model_identity, "model A") do
      key = Postpro::Depth.fingerprint([0.0, 0.25, 0.5])
      assert_equal key, Postpro::Depth.fingerprint([0.0, 0.25, 0.5])
      refute_equal key, Postpro::Depth.fingerprint([0.5, 0.25, 0.0])
      key
    end
    Postpro::Depth.stub(:model_identity, "model B") do
      refute_equal first, Postpro::Depth.fingerprint([0.0, 0.25, 0.5])
    end
  end

  def test_contact_sheet_preserves_landscape_and_portrait_frames
    Dir.mktmpdir do |dir|
      paths = [[320, 200], [200, 320]].map.with_index do |(width, height), index|
        path = File.join(dir, "#{index}.png")
        Vips::Image.black(width, height).new_from_image([90, 120, 150]).write_to_file(path)
        path
      end
      takes = paths.map.with_index { |path, i| { path: path, take: i + 1, look: "soft & quiet" } }
      cells = takes.map { |entry| contact_cell(entry) }
      assert_equal [480, 480], cells.map(&:width)
      assert_equal cells.first.height, cells.last.height
      assert_operator cells.first.height, :>, 720
      assert_equal [90, 120, 150], cells.first.getpoint(240, 360)
      assert_equal [90, 120, 150], cells.last.getpoint(240, 360)
      assert_equal 968, contact_sheet_image(takes).width
      long = contact_label("03: " + "unusually long caption " * 15, 480)
      assert_equal 480, long.width
      assert_operator long.height, :>, 25
      assert_operator long.max, :>, 17
    end
  end

  def test_local_print_changes_center_but_preserves_outside_pixels
    # ruby-vips does not retain the memory buffer, so keep it alive until the
    # lazy dodge/burn pipelines have been evaluated.
    bytes = ([96, 96, 96] * 81).pack("C*")
    image = Vips::Image.new_from_memory_copy(bytes, 9, 9, 3, :uchar)
                       .copy(interpretation: :srgb)
    region = { "x" => 0.5, "y" => 0.5, "radius_x" => 0.3, "radius_y" => 0.3, "stops" => 1 }
    dodged = local_dodge_burn(image, region)
    burned = local_dodge_burn(image, region.merge("stops" => -1))
    assert_operator dodged.getpoint(4, 4).first, :>, 96
    assert_operator burned.getpoint(4, 4).first, :<, 96
    assert_equal image.getpoint(0, 0), dodged.getpoint(0, 0)
    assert_equal image.getpoint(0, 0), burned.getpoint(0, 0)
    expected = HD.linear_to_srgb(HD.srgb_to_linear(96.0 / 255) * 2) * 255
    assert_in_delta expected, dodged.getpoint(4, 4).first, 2
  end

  def test_mid_grey_is_decoded_before_linear_luminance_is_measured
    report = report_pixel(128, 128, 128)
    expected = HD.srgb_to_linear(128.0 / 255.0)

    assert_in_delta expected, report.dig(:exposure, :mean_luminance), 1e-6
    refute_in_delta 128.0 / 255.0, report.dig(:exposure, :mean_luminance), 0.05
    assert_includes report.fetch(:sampling), "linear-light"
  end

  def test_primary_red_uses_linear_rec709_weight
    report = report_pixel(255, 0, 0)

    assert_in_delta 0.2126, report.dig(:exposure, :mean_luminance), 1e-6
  end

  def test_primary_green_uses_linear_rec709_weight
    report = report_pixel(0, 255, 0)

    assert_in_delta 0.7152, report.dig(:exposure, :mean_luminance), 1e-6
  end

  def test_primary_blue_uses_linear_rec709_weight
    report = report_pixel(0, 0, 255)

    assert_in_delta 0.0722, report.dig(:exposure, :mean_luminance), 1e-6
  end

  def test_srgb_transfer_functions_round_trip_reference_values
    [0.0, 0.0031308, 0.04045, 0.18, 0.5, 1.0].each do |encoded|
      decoded = HD.srgb_to_linear(encoded)
      assert_in_delta encoded, HD.linear_to_srgb(decoded), 5e-8
    end
  end

  # Sharma, Wu and Dalal, CIEDE2000 implementation notes and supplementary test data.
  def test_ciede2000_matches_published_reference_pairs
    pairs = [
      [[50.0000, 2.6772, -79.7751], [50.0000, 0.0000, -82.7485], 2.0425],
      [[50.0000, 3.1571, -77.2803], [50.0000, 0.0000, -82.7485], 2.8615],
      [[50.0000, 2.8361, -74.0200], [50.0000, 0.0000, -82.7485], 3.4412],
      [[50.0000, 0.0000, 0.0000], [50.0000, -1.0000, 2.0000], 2.3669],
      [[50.0000, 2.4900, -0.0010], [50.0000, -2.4900, 0.0009], 7.1792],
    ]

    pairs.each do |left, right, expected|
      assert_in_delta expected, Postpro::QualityAnalyzer.delta_e_2000(left, right), 5e-5
    end
  end

  def test_ciede2000_rejects_invalid_lab_triples
    assert_raises(ArgumentError) do
      Postpro::QualityAnalyzer.delta_e_2000([50.0, 1.0], [50.0, 0.0, 0.0])
    end
    assert_raises(ArgumentError) do
      Postpro::QualityAnalyzer.delta_e_2000([50.0, Float::NAN, 0.0], [50.0, 0.0, 0.0])
    end
  end

  def test_compare_images_reports_zero_for_identical_reference
    image = Vips::Image.new_from_memory_copy([128, 128, 128].pack("C*"), 1, 1, 3, :uchar)
                  .copy(interpretation: :srgb)
    report = Postpro::QualityAnalyzer.compare_images(image, image)

    assert_equal "CIEDE2000", report.fetch(:method)
    assert_equal 1, report.fetch(:sample_count)
    assert_in_delta 0.0, report.fetch(:mean_delta_e_2000), 1e-9
  end

  def test_compare_images_refuses_unaligned_dimensions
    reference = Vips::Image.new_from_memory_copy([0, 0, 0].pack("C*"), 1, 1, 3, :uchar)
    actual = Vips::Image.new_from_memory_copy([0, 0, 0, 0, 0, 0].pack("C*"), 2, 1, 3, :uchar)

    assert_raises(ArgumentError) do
      Postpro::QualityAnalyzer.compare_images(reference, actual)
    end
  end

  def test_d65_to_d65_spectral_adaptation_is_identity
    matrix = Spectral.adaptation_matrix(Spectral::D65_KELVIN, Spectral::D65_KELVIN)

    3.times do |row|
      3.times do |column|
        expected = row == column ? 1.0 : 0.0
        assert_in_delta expected, matrix[row][column], 1e-9
      end
    end
  end
end
