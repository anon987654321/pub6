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

end
