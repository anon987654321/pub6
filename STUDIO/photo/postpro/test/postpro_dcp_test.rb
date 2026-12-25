# frozen_string_literal: true

require "minitest/autorun"
require_relative "../dcp"

class TestPostproDCP < Minitest::Test
  DCP = Postpro::DCP

  # Synthetic profiles only; no vendor data or native library required.
  def profile(entries, little: true)
    short = little ? "v" : "n"
    long = little ? "V" : "N"
    float = little ? "e*" : "g*"
    offset = 8 + 2 + entries.length * 12 + 4
    data = +"".b
    directory = entries.map do |tag, type, values|
      bytes = values.pack(type == 11 ? float : "#{long}*")
      field = if bytes.bytesize <= 4
                bytes.ljust(4, "\0")
              else
                pointer = [offset + data.bytesize].pack(long)
                data << bytes
                pointer
              end
      [tag, type].pack("#{short}2") + [values.length].pack(long) + field
    end.join
    (little ? "II" : "MM") + [0x4352].pack(short) + [8].pack(long) + [entries.length].pack(short) + directory + [0].pack(long) + data
  end

  def entries
    [[50940, 11, [0, 0, 0.5, 0.25, 1, 1]], [50981, 4, [1, 2, 1]], [50982, 11, [0, 1, 1, 5, 0.75, 1.25]]]
  end

  def test_both_byte_orders
    [true, false].each do |little|
      dcp = DCP.new(profile(entries, little:))
      assert_equal [[0, 0], [0.5, 0.25], [1, 1]], dcp.tone_curve
      assert_equal({ dimensions: [1, 2, 1], values: [0, 1, 1, 5, 0.75, 1.25] }, dcp.table(:look))
      assert_nil dcp.table(:hue_sat_1)
    end
  end

  def test_truncated_payload
    assert_raises(DCP::Error) { DCP.new(profile(entries).byteslice(0...-1)).table(:look) }
  end

  def test_duplicate_tag
    assert_raises(DCP::Error) { DCP.new(profile(entries + [entries.first])) }
  end

  def test_nonfinite_and_negative_scale
    [Float::NAN, Float::INFINITY, -1].each do |bad|
      invalid = entries
      invalid.last.last[1] = bad
      assert_raises(DCP::Error) { DCP.new(profile(invalid)).table(:look) }
    end
  end

  def test_wrong_dimensions
    invalid = entries
    invalid[1][2] = [2, 2, 1]
    assert_raises(DCP::Error) { DCP.new(profile(invalid)).table(:look) }
  end

  def test_unordered_curve
    assert_raises(DCP::Error) { DCP.new(profile([[50940, 11, [0, 0, 0, 1]]])).tone_curve }
  end

  def test_wrong_magic_and_size
    assert_raises(DCP::Error) { DCP.new("II" + "\0" * 6) }
    assert_raises(DCP::Error) { DCP.new("x" * (DCP::MAX_BYTES + 1)) }
  end
  def test_encoding_defaults_and_explicit_values
    assert_equal :linear, DCP.new(profile(entries)).encoding(:look)
    assert_equal :srgb, DCP.new(profile(entries + [[51108, 4, [1]]])).encoding(:look)
    assert_raises(DCP::Error) { DCP.new(profile(entries + [[51108, 4, [2]]])).encoding(:look) }
    assert_raises(DCP::Error) { DCP.new(profile(entries + [[51108, 4, [0, 1]]])).encoding(:look) }
  end

  def test_saturation_fastest_and_trilinear_midpoint
    values = 2.times.flat_map do |v|
      2.times.flat_map do |h|
        2.times.flat_map { |s| [100 * v + 10 * h + s, 1.0, 1.0] }
      end
    end
    table = { dimensions: [2, 2, 2], values: }
    assert_equal [111.0, 1.0, 1.0], DCP.sample(table, hue: 180, saturation: 1, value: 1)
    assert_equal [55.5, 1.0, 1.0], DCP.sample(table, hue: 90, saturation: 0.5, value: 0.5)
    assert_equal [55.5, 1.0, 1.0], DCP.sample(table, hue: 270, saturation: 0.5, value: 0.5)
    assert_equal [55.5, 1.0, 1.0], DCP.sample(table, hue: -90, saturation: 0.5, value: 0.5)
    assert_equal [0.0, 1.0, 1.0], DCP.sample(table, hue: 360, saturation: 0, value: 0)
  end

  def test_single_value_and_hue_axes
    table = DCP.new(profile(entries)).table(:look)
    assert_equal [2.5, 0.875, 1.125], DCP.sample(table, hue: 123, saturation: 0.5, value: 0.9)
    assert_raises(DCP::Error) { DCP.sample(table, hue: Float::NAN, saturation: 0, value: 0) }
    assert_raises(DCP::Error) { DCP.sample(table, hue: 0, saturation: 1.1, value: 0) }
  end

  def test_value_encoding
    assert_equal 0.5, DCP.value_coordinate(0.5, encoding: :linear)
    assert_in_delta 0.73535698, DCP.value_coordinate(0.5, encoding: :srgb), 1e-7
    assert_in_delta 0.001292, DCP.value_coordinate(0.0001, encoding: :srgb), 1e-9
    assert_raises(DCP::Error) { DCP.value_coordinate(0.5, encoding: :unknown) }
  end

  def test_diagnostic_curve
    points = DCP.new(profile(entries)).tone_curve
    assert_equal 0.0, DCP.curve_value(points, 0)
    assert_equal 0.125, DCP.curve_value(points, 0.25)
    assert_equal 0.625, DCP.curve_value(points, 0.75)
    assert_equal 1.0, DCP.curve_value(points, 1)
    assert_raises(DCP::Error) { DCP.curve_value(points, -1) }
  end

  def test_prophoto_conversion_reference_primaries
    expected = [0.529276977623, 0.098365859540, 0.016875340921]
    expected.zip(DCP.to_prophoto([1, 0, 0])).each { |a, b| assert_in_delta a, b, 1e-9 }
    DCP.to_prophoto([1, 1, 1]).each { |v| assert_in_delta 1, v, 1e-6 }
  end

  def test_identity_look_round_trips
    identity = [[50981, 4, [2, 2, 2]], [50982, 11, [0, 1, 1] * 8]]
    [0, 1].each do |encoding|
      transform = DCP.new(profile(identity + [[51108, 4, [encoding]]])).look_transform(gamut: :reject)
      [0, 0.02, 0.18, 0.5, 1].repeated_permutation(3) do |rgb|
        result = transform.call(rgb)
        refute result.fetch(:clipped)
        rgb.zip(result.fetch(:rgb)).each { |a, b| assert_in_delta a, b, 2e-6 }
      end
    end
  end

  def test_value_scale_is_applied_in_declared_encoding
    data = [[50981, 4, [1, 2, 2]], [50982, 11, [0, 1, 0.5] * 4]]
    [0, 1].each do |encoding|
      transform = DCP.new(profile(data + [[51108, 4, [encoding]]])).look_transform(gamut: :reject)
      result = transform.call([0.6] * 3).fetch(:rgb)
      expected = encoding == 1 ? 0.3 : DCP.value_coordinate(DCP.decode_srgb(0.6) * 0.5, encoding: :srgb)
      result.each { |value| assert_in_delta expected, value, 1e-6 }
    end
  end

  def test_gamut_policy_and_invalid_input
    data = [[50981, 4, [1, 2, 1]], [50982, 11, [0, 2, 1] * 2]]
    dcp = DCP.new(profile(data))
    assert_raises(DCP::Error) { dcp.look_transform(gamut: :reject).call([1, 0, 0]) }
    result = dcp.look_transform(gamut: :clip).call([1, 0, 0])
    assert result.fetch(:clipped)
    assert result.fetch(:rgb).all? { |v| v.between?(0, 1) }
    assert_raises(DCP::Error) { dcp.look_transform(gamut: :clip).call([0, 1]) }
    assert_raises(DCP::Error) { dcp.look_transform(gamut: :clip).call([0, Float::NAN, 1]) }
    assert_raises(DCP::Error) { dcp.look_transform(gamut: :unknown) }
  end

  def test_hsv_hue_wrap
    assert_equal [1, 0, 0], DCP.hsv_to_rgb(360, 1, 1)
    assert_equal [1, 0, 1], DCP.hsv_to_rgb(-60, 1, 1)
    assert_equal [120, 1, 1], DCP.rgb_to_hsv([0, 1, 0])
    assert_equal [0, 0, 0.5], DCP.rgb_to_hsv([0.5] * 3)
  end
  def test_spline_interpolates_knots_without_overshoot
    points = [[0, 0], [0.1, 0.4], [0.3, 0.4], [0.6, 0.7], [1, 1]]
    curve = DCP.tone_spline(points)
    points.each { |x, y| assert_in_delta y, curve.call(x), 1e-12 }
    samples = (0..1000).map { |i| curve.call(i / 1000.0) }
    assert samples.each_cons(2).all? { |a, b| b >= a - 1e-12 }
    assert samples.all? { |v| v.between?(0, 1) }
    assert_raises(DCP::Error) { DCP.tone_spline([[0, 0], [0, 1]]) }
    assert_raises(DCP::Error) { DCP.tone_spline(nil) }
  end

  def test_turning_spline_and_identity
    curve = DCP.tone_spline([[0, 0], [0.25, 0.9], [0.5, 0.2], [1, 0.8]])
    [[0, 0.25, 0, 0.9], [0.25, 0.5, 0.2, 0.9], [0.5, 1, 0.2, 0.8]].each do |x0, x1, lo, hi|
      101.times { |i| assert curve.call(x0 + (x1 - x0) * i / 100).between?(lo, hi) }
    end
    identity = DCP.tone_spline([[0, 0], [0.4, 0.4], [1, 1]])
    101.times { |i| assert_in_delta i / 100.0, identity.call(i / 100.0), 1e-12 }
  end

  def test_tone_preserves_relative_channel_position
    curve = DCP.tone_spline([[0, 0], [0.5, 0.25], [1, 1]])
    assert_equal [0.25] * 3, DCP.tone_rgb([0.5] * 3, curve)
    r, g, b = DCP.tone_rgb([0.2, 0.4, 0.6], curve)
    assert_in_delta 0.5, (g - r) / (b - r), 1e-12
  end

  def test_oklab_reference_and_gamut_compression
    expected = [0.62795536, 0.22486306, 0.12584630]
    expected.zip(DCP.oklab([1, 0, 0])).each { |a, b| assert_in_delta a, b, 1e-7 }
    input = [1.2, 0.2, -0.1]
    mapped = DCP.compress_gamut(input)
    assert mapped.all? { |v| v.between?(0, 1) }
    l, a, b = DCP.oklab(input)
    ml, ma, mb = DCP.oklab(mapped)
    assert_in_delta l, ml, 1e-6
    assert_in_delta Math.atan2(b, a), Math.atan2(mb, ma), 1e-6
    assert Math.hypot(ma, mb) < Math.hypot(a, b)
    assert_equal [0.1, 0.2, 0.3], DCP.compress_gamut([0.1, 0.2, 0.3])
  end

  def test_experimental_transform_reports_compression_and_tone
    data = [[50981, 4, [1, 2, 1]], [50982, 11, [0, 2, 1] * 2], [50940, 11, [0, 0, 0.5, 0.25, 1, 1]]]
    dcp = DCP.new(profile(data))
    output = dcp.look_transform(gamut: :compress).call([1, 0, 0])
    assert output.fetch(:compressed)
    refute output.fetch(:clipped)
    assert output.fetch(:rgb).all? { |v| v.between?(0, 1) }
    untreated = dcp.look_transform(gamut: :compress).call([0.5] * 3).fetch(:rgb)
    toned = dcp.look_transform(gamut: :compress, tone: :spline).call([0.5] * 3).fetch(:rgb)
    assert toned.first < untreated.first
    toned.each { |v| assert_in_delta toned.first, v, 1e-6 }
    assert_raises(DCP::Error) { dcp.look_transform(gamut: :compress, tone: :unknown) }
  end

end
