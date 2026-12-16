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
end
