# frozen_string_literal: true

require "minitest/autorun"
begin
  require_relative "../dcp_image"
rescue LoadError => error
  # The library binds libvips at load; a machine without it still runs the rest.
  warn "skipping the DCP image tests: #{error.message.lines.first.chomp}"
  return
end

class TestPostproDCPImage < Minitest::Test
  DCPImage = Postpro::DCPImage

  # The image adapter is tested with a deterministic nonlinear transform,
  # independent of vendor profiles and the binary decoder.
  class Synthetic
    def initialize(identity: false)
      @identity = identity
    end

    def look_transform(gamut:, tone:)
      lambda do |(r, g, b)|
        rgb = @identity ? [r, g, b] : [r**2, g * (0.5 + b * 0.5), 0.25 * r + 0.75 * b]
        { rgb:, clipped: false, compressed: false, limited: false }
      end
    end
  end

  def image(values, bands = 3, interpretation: :srgb)
    Vips::Image.new_from_memory_copy(values.pack("C*"), values.size / bands, 1, bands, :uchar).copy(interpretation:)
  end

  def test_identity_and_alpha
    values = [0, 0, 0, 0, 255, 255, 255, 255, 127, 64, 1, 33, 255, 0, 128, 7]
    source = image(values, 4)
    cube = DCPImage.new(Synthetic.new(identity: true), size: 17)
    output = cube.apply(source)
    assert_equal values, output.write_to_memory.unpack("C*")
    assert_equal values, source.write_to_memory.unpack("C*")
    assert_equal [4, 1, 4, :srgb, :uchar], [output.width, output.height, output.bands, output.interpretation, output.format]
  end

  def test_native_interpolation_against_exact_pixels
    values = [0, 17, 63, 128, 199, 254, 255].repeated_permutation(3).to_a.flatten
    profile = Synthetic.new
    cube = DCPImage.new(profile, size: 17)
    output = cube.apply(image(values)).write_to_memory.unpack("C*")
    expected = values.each_slice(3).flat_map do |rgb|
      profile.look_transform(gamut: :compress, tone: :none).call(rgb.map { |v| v / 255.0 }).fetch(:rgb).map { |v| (255 * v).round }
    end
    assert_operator expected.zip(output).map { |a, b| (a - b).abs }.max, :<=, 1
    assert_equal({ clipped: 0, compressed: 0, limited: 0 }, cube.node_counts)
  end

  def test_refuses_ambiguous_input
    cube = DCPImage.new(Synthetic.new, size: 17)
    assert_raises(Postpro::DCP::Error) { cube.apply(image([1, 2, 3], interpretation: :multiband)) }
    assert_raises(Postpro::DCP::Error) { cube.apply(image([1, 2, 3]).cast(:float)) }
    tagged = image([1, 2, 3])
    tagged.set_type(Vips::BLOB_TYPE, "icc-profile-data", "test")
    assert_raises(Postpro::DCP::Error) { cube.apply(tagged) }
    assert_raises(Postpro::DCP::Error) { DCPImage.new(Synthetic.new, size: 99) }
    assert_raises(Postpro::DCP::Error) { DCPImage.new(Synthetic.new, gamut: :reject) }
  end
end
