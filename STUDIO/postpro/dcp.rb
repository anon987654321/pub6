# frozen_string_literal: true

module Postpro
  # Read-only DNG camera profile decoder. No colour transform is implied.
  class DCP
    class Error < StandardError; end

    # Linear-light matrices composed from W3C CSS Color 4: sRGB/XYZ D65,
    # Bradford D65/D50 adaptation and XYZ D50/ProPhoto RGB.
    SRGB_TO_PROPHOTO = [
      [0.529276977623, 0.330154501978, 0.140568520399].freeze,
      [0.098365859540, 0.873470712907, 0.028163427553].freeze,
      [0.016875340921, 0.117659414256, 0.865465244822].freeze,
    ].freeze
    PROPHOTO_TO_SRGB = [
      [2.034380849517, -0.727635789934, -0.306745059583].freeze,
      [-0.228825731633, 1.231742541190, -0.002916809557].freeze,
      [-0.008558828784, -0.153266702138, 1.161825530922].freeze,
    ].freeze
    GAMUT_EPSILON = 1e-6

    MAX_BYTES = 8 * 1024 * 1024
    MAX_TAGS = 128
    MAX_VALUES = 262_144
    TABLES = { hue_sat_1: [50938, 50937], hue_sat_2: [50939, 50937], look: [50982, 50981] }.freeze

    def self.read(path)
      File.open(path, "rb") { |file| new(file.read(MAX_BYTES + 1)) }
    end

    def initialize(bytes)
      raise Error, "invalid profile size" unless bytes.is_a?(String) && bytes.bytesize.between?(8, MAX_BYTES)
      @bytes = bytes.b.dup.freeze
      @little = case @bytes.byteslice(0, 2)
                when "II" then true
                when "MM" then false
                else raise Error, "invalid byte order"
                end
      raise Error, "invalid DCP magic" unless uint(2, 2) == 0x4352
      offset = uint(4, 4)
      raise Error, "invalid IFD offset" if offset < 8
      count = uint(offset, 2)
      raise Error, "too many tags" if count > MAX_TAGS
      slice(offset, 2 + count * 12 + 4)
      @tags = {}
      count.times do |index|
        entry = offset + 2 + index * 12
        tag = uint(entry, 2)
        raise Error, "duplicate tag #{tag}" if @tags.key?(tag)
        @tags[tag] = [uint(entry + 2, 2), uint(entry + 4, 4), entry + 8]
      end
      raise Error, "multiple IFDs unsupported" unless uint(offset + 2 + count * 12, 4).zero?
    end

    def tone_curve
      return unless @tags.key?(50940)
      values = floats(50940)
      raise Error, "invalid tone curve length" unless values.length >= 4 && values.length.even?
      points = values.each_slice(2).to_a
      unless values.all? { |value| value.between?(0.0, 1.0) } && points.each_cons(2).all? { |a, b| a[0] < b[0] }
        raise Error, "invalid tone curve domain"
      end
      points
    end

    def table(name)
      tag, dimension_tag = TABLES.fetch(name)
      return unless @tags.key?(tag)
      dimensions = payload(dimension_tag, 4, 4).unpack(@little ? "V*" : "N*")
      unless dimensions.length == 3 && dimensions.all?(&:positive?) && dimensions[1] >= 2
        raise Error, "invalid table dimensions"
      end
      values = floats(tag)
      unless dimensions.reduce(3, :*) == values.length && values.each_slice(3).all? { |_, s, v| s >= 0 && v >= 0 }
        raise Error, "invalid table shape or scale"
      end
      { dimensions:, values: }
    end

    # DNG stores saturation fastest, then hue, then value. Hue coordinates
    # wrap; saturation and value include both endpoints. See DNG 1.6 and
    # dng_hue_sat_map / dng_reference in Adobe's SDK.
    def encoding(name)
      TABLES.fetch(name)
      tag = name == :look ? 51108 : 51107
      return :linear unless @tags.key?(tag)
      bytes = payload(tag, 4, 4)
      raise Error, "invalid table encoding count" unless bytes.bytesize == 4
      case bytes.unpack1(@little ? "V" : "N")
      when 0 then :linear
      when 1 then :srgb
      else raise Error, "unsupported table encoding"
      end
    end

    # Diagnostic sampler, not a renderer. Coordinates are already in the
    # profile's HSV working space and encoding. Hue shifts are signed degrees,
    # not angles to be independently wrapped during interpolation.
    def self.sample(table, hue:, saturation:, value:)
      h_count, s_count, v_count = table.fetch(:dimensions)
      values = table.fetch(:values)
      hue = Float(hue)
      raise Error, "invalid hue" unless hue.finite?
      h = (hue % 360.0) / 360.0 * h_count
      s = unit(saturation) * (s_count - 1)
      v = unit(value) * (v_count - 1)
      hi = h.floor % h_count
      si = s.floor
      vi = v.floor
      axes = [
        [[hi, 1 - (h - h.floor)], [(hi + 1) % h_count, h - h.floor]],
        [[si, 1 - (s - si)], [[si + 1, s_count - 1].min, s - si]],
        [[vi, 1 - (v - vi)], [[vi + 1, v_count - 1].min, v - vi]],
      ]
      result = [0.0, 0.0, 0.0]
      axes[0].product(axes[1], axes[2]).each do |(hh, hw), (ss, sw), (vv, vw)|
        index = ((vv * h_count + hh) * s_count + ss) * 3
        3.times { |channel| result[channel] += values.fetch(index + channel) * hw * sw * vw }
      end
      result
    end

    # Encode only the value coordinate for a 3D lookup. This does not apply
    # the resulting value scale or convert an RGB image between colour spaces.
    def self.value_coordinate(value, encoding:)
      value = unit(value)
      case encoding
      when :linear then value
      when :srgb then value <= 0.0031308 ? 12.92 * value : 1.055 * value**(1.0 / 2.4) - 0.055
      else raise Error, "unsupported table encoding"
      end
    end

    # Piecewise-linear diagnostic curve. Adobe's rendering spline and
    # channel-preserving tone application are deliberately not implied.
    def self.curve_value(points, input)
      input = unit(input)
      return points.first.last if input <= points.first.first
      return points.last.last if input >= points.last.first
      right = points.bsearch_index { |x, _| x >= input }
      x0, y0 = points.fetch(right - 1)
      x1, y1 = points.fetch(right)
      y0 + (y1 - y0) * (input - x0) / (x1 - x0)
    end

    # Experimental, display-referred look-only transform. The caller must
    # supply normalized encoded sRGB, not raw sensor values or arbitrary ICC
    # data. Neither camera matrices, exposure ramp nor tone curves are applied.
    # Reference: Adobe DNG SDK dng_render.cpp / dng_reference.cpp.
    def look_transform(gamut:)
      raise Error, "gamut policy must be :reject or :clip" unless [:reject, :clip].include?(gamut)
      data = table(:look)
      raise Error, "missing look table" unless data
      space = data.fetch(:dimensions).last == 1 ? :linear : encoding(:look)
      lambda do |rgb|
        working = self.class.to_prophoto(rgb).map { |v| v.clamp(0.0, 1.0) }
        h, s, v = self.class.rgb_to_hsv(working)
        encoded = self.class.value_coordinate(v, encoding: space)
        shift, saturation_scale, value_scale = self.class.sample(data, hue: h, saturation: s, value: encoded)
        adjusted = (encoded * value_scale).clamp(0.0, 1.0)
        value = space == :srgb ? self.class.decode_srgb(adjusted) : adjusted
        changed = self.class.hsv_to_rgb(h + shift, (s * saturation_scale).clamp(0.0, 1.0), value)
        linear = self.class.multiply(PROPHOTO_TO_SRGB, changed)
        clipped = linear.any? { |channel| channel < -GAMUT_EPSILON || channel > 1 + GAMUT_EPSILON }
        raise Error, "look result outside sRGB gamut" if clipped && gamut == :reject
        { rgb: linear.map { |channel| self.class.value_coordinate(channel.clamp(0.0, 1.0), encoding: :srgb) }, clipped: }
      end
    end

    def self.decode_srgb(value)
      value = unit(value)
      value <= 0.04045 ? value / 12.92 : ((value + 0.055) / 1.055)**2.4
    end

    def self.to_prophoto(rgb)
      multiply(SRGB_TO_PROPHOTO, triplet(rgb).map { |channel| decode_srgb(channel) })
    end

    def self.rgb_to_hsv(rgb)
      r, g, b = triplet(rgb)
      hi, lo = [r, g, b].max, [r, g, b].min
      delta = hi - lo
      return [0.0, 0.0, hi] if delta.zero?
      h = if hi == r
            (g - b) / delta
          elsif hi == g
            2 + (b - r) / delta
          else
            4 + (r - g) / delta
          end
      [(h * 60) % 360, delta / hi, hi]
    end

    def self.hsv_to_rgb(hue, saturation, value)
      h = Float(hue)
      raise Error, "invalid hue" unless h.finite?
      h = (h % 360) / 60
      s, v = unit(saturation), unit(value)
      chroma = v * s
      x = chroma * (1 - (h % 2 - 1).abs)
      channels = case h.floor
                 when 0 then [chroma, x, 0]
                 when 1 then [x, chroma, 0]
                 when 2 then [0, chroma, x]
                 when 3 then [0, x, chroma]
                 when 4 then [x, 0, chroma]
                 else [chroma, 0, x]
                 end
      channels.map { |channel| channel + v - chroma }
    end

    def self.multiply(matrix, rgb)
      matrix.map { |row| row.zip(rgb).sum { |coefficient, value| coefficient * value } }
    end

    def self.triplet(rgb)
      raise Error, "expected three RGB channels" unless rgb.is_a?(Array) && rgb.length == 3
      rgb.map { |channel| unit(channel) }
    end
    private_class_method :triplet

    def self.unit(value)
      value = Float(value)
      raise Error, "coordinate outside unit interval" unless value.finite? && value.between?(0, 1)
      value
    end
    private_class_method :unit

    private

    def slice(offset, length)
      raise Error, "profile bounds exceeded" unless offset >= 0 && length >= 0 && offset + length <= @bytes.bytesize
      @bytes.byteslice(offset, length)
    end

    def uint(offset, width)
      slice(offset, width).unpack1(width == 2 ? (@little ? "v" : "n") : (@little ? "V" : "N"))
    end

    def payload(tag, expected_type, width)
      type, count, field = @tags.fetch(tag) { raise Error, "missing tag #{tag}" }
      raise Error, "invalid tag #{tag}" unless type == expected_type && count.between?(1, MAX_VALUES)
      length = count * width
      slice(length <= 4 ? field : uint(field, 4), length)
    end

    def floats(tag)
      values = payload(tag, 11, 4).unpack(@little ? "e*" : "g*")
      raise Error, "nonfinite table #{tag}" unless values.all?(&:finite?)
      values
    end
  end
end
