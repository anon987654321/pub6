# frozen_string_literal: true

require "vips"
require_relative "dcp"

module Postpro
  # Opt-in approximation of DCP#look_transform, not a raw-camera renderer.
  # Input must be orientation-normalized, unpremultiplied, encoded 8-bit sRGB.
  # Normalize arbitrary ICC inputs before calling; never infer their space.
  class DCPImage
    MAX_PIXELS = 16_000_000
    SIZES = [17, 33, 65].freeze

    attr_reader :size, :node_counts

    def initialize(profile, size: 33, gamut: :compress, tone: :none)
      raise DCP::Error, "unsupported cube size" unless SIZES.include?(size)
      # Reject cannot be guaranteed between sampled nodes.
      raise DCP::Error, "cube requires :compress or :clip" unless [:compress, :clip].include?(gamut)
      @size = size
      transform = profile.look_transform(gamut:, tone:)
      counts = { clipped: 0, compressed: 0, limited: 0 }
      values = []
      size.times do |b|
        size.times do |g|
          size.times do |r|
            result = transform.call([r, g, b].map { |v| v.to_f / (size - 1) })
            counts.each_key { |key| counts[key] += 1 if result.fetch(key) }
            values.concat(result.fetch(:rgb))
          end
        end
      end
      @node_counts = counts.freeze
      @cube = Vips::Image.new_from_memory_copy(values.pack("f*"), size * size, size, 3, :float)
    end

    # The cube is packed R-fastest into a 2D image (x=r+g*N, y=b).
    # Native nearest-neighbour gathers and eight weighted corners implement
    # trilinear interpolation without a Ruby loop over image pixels.
    def apply(image)
      unless image.format == :uchar && image.interpretation == :srgb && [3, 4].include?(image.bands)
        raise DCP::Error, "expected 8-bit sRGB RGB or RGBA"
      end
      raise DCP::Error, "embedded ICC requires explicit normalization" unless image.get_typeof("icc-profile-data").zero?
      raise DCP::Error, "image pixel budget exceeded" if image.width * image.height > MAX_PIXELS
      rgb = image.extract_band(0, n: 3).cast(:float) * ((size - 1) / 255.0)
      lower = rgb.floor
      lower = (lower >= size - 1).ifthenelse(size - 2, lower)
      fraction = rgb - lower
      r, g, b = lower.bandsplit
      fr, fg, fb = fraction.bandsplit
      nearest = Vips::Interpolate.new(:nearest)
      output = nil
      [0, 1].repeated_permutation(3) do |dr, dg, db|
        index = (r + dr + (g + dg) * size).bandjoin(b + db)
        weight = (dr.zero? ? fr * -1 + 1 : fr) * (dg.zero? ? fg * -1 + 1 : fg) * (db.zero? ? fb * -1 + 1 : fb)
        corner = @cube.mapim(index, interpolate: nearest) * weight
        output = output ? output + corner : corner
      end
      output = (output * 255).rint.cast(:uchar)
      output = output.bandjoin(image.extract_band(3)) if image.bands == 4
      output.copy(interpretation: :srgb)
    end
  end
end
