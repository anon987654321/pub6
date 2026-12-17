# frozen_string_literal: true

module Postpro
  # Read-only DNG profile decoder and opt-in experimental display transform.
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
    # data. Camera matrices and exposure ramp are not applied. The optional
    # shape-preserving tone spline is an experiment, not Adobe spline parity.
    # Reference: Adobe DNG SDK dng_render.cpp / dng_reference.cpp.
    def look_transform(gamut:, tone: :none)
      raise Error, "unsupported gamut policy" unless [:reject, :clip, :compress].include?(gamut)
      raise Error, "unsupported tone policy" unless [:none, :spline].include?(tone)
      curve = tone == :spline ? self.class.tone_spline(tone_curve) : nil
      data = table(:look)
      raise Error, "missing look table" unless data
      space = data.fetch(:dimensions).last == 1 ? :linear : encoding(:look)
      look_pixel_transform(data, space, curve, gamut)
    end

    # The per-pixel lambda: sample the look table in HSV space, re-encode and
    # admit or repair the result against the sRGB gamut policy.
    def look_pixel_transform(data, space, curve, gamut)
      lambda do |rgb|
        working = self.class.to_prophoto(rgb).map { |v| v.clamp(0.0, 1.0) }
        h, s, v = self.class.rgb_to_hsv(working)
        encoded = self.class.value_coordinate(v, encoding: space)
        shift, saturation_scale, value_scale = self.class.sample(data, hue: h, saturation: s, value: encoded)
        scaled_value = encoded * value_scale
        scaled_saturation = s * saturation_scale
        limited = scaled_value > 1 || scaled_saturation > 1
        adjusted = scaled_value.clamp(0.0, 1.0)
        value = space == :srgb ? self.class.decode_srgb(adjusted) : adjusted
        changed = self.class.hsv_to_rgb(h + shift, scaled_saturation.clamp(0.0, 1.0), value)
        changed = self.class.tone_rgb(changed, curve) if curve
        linear = self.class.multiply(PROPHOTO_TO_SRGB, changed)
        outside = !self.class.in_gamut?(linear)
        raise Error, "look result outside sRGB gamut" if outside && gamut == :reject
        compressed = outside && gamut == :compress
        linear = self.class.compress_gamut(linear) if compressed
        { rgb: linear.map { |channel| self.class.value_coordinate(channel.clamp(0.0, 1.0), encoding: :srgb) },
          clipped: outside && gamut == :clip, compressed:, limited: }
      end
    end

    # Monotone piecewise cubic Hermite interpolation. Interior tangents use
    # the weighted harmonic mean; endpoint tangents use the adjacent secant.
    # Flat or turning intervals get zero tangents. No overshoot of knots.
    def self.tone_spline(points)
      raise Error, "missing tone curve" unless points && points.length >= 2
      points = points.map { |x, y| [unit(x), unit(y)] }
      widths = points.each_cons(2).map { |a, b| b[0] - a[0] }
      raise Error, "invalid spline knots" unless widths.all?(&:positive?)
      slopes = points.each_cons(2).zip(widths).map { |(a, b), width| (b[1] - a[1]) / width }
      tangents = [slopes.first]
      slopes.each_cons(2).with_index do |(left, right), index|
        w1 = 2 * widths[index + 1] + widths[index]
        w2 = widths[index + 1] + 2 * widths[index]
        tangents << (left * right <= 0 ? 0.0 : (w1 + w2) / (w1 / left + w2 / right))
      end
      tangents << slopes.last
      lambda do |input|
        x = unit(input)
        next points.first.last if x <= points.first.first
        next points.last.last if x >= points.last.first
        i = points.bsearch_index { |knot, _| knot >= x } - 1
        x0, y0 = points[i]
        y1 = points[i + 1][1]
        width = widths[i]
        t = (x - x0) / width
        y = (2 * t**3 - 3 * t**2 + 1) * y0 + (t**3 - 2 * t**2 + t) * width * tangents[i] +
            (-2 * t**3 + 3 * t**2) * y1 + (t**3 - t**2) * width * tangents[i + 1]
        y.clamp(*[y0, y1].minmax)
      end
    end

    # Map the dark and bright channels, then preserve the intermediate
    # channel's relative position. Neutral pixels stay neutral.
    def self.tone_rgb(rgb, curve)
      lo, hi = rgb.minmax
      low = curve.call(lo)
      return [low] * 3 if hi == lo
      high = curve.call(hi)
      rgb.map { |channel| low + (high - low) * (channel - lo) / (hi - lo) }
    end

    def self.in_gamut?(rgb)
      rgb.all? { |channel| channel.finite? && channel.between?(-GAMUT_EPSILON, 1 + GAMUT_EPSILON) }
    end

    # Oklab matrices: Björn Ottosson, 2020. Signed cube roots are needed for
    # extended linear RGB, including negative channels outside sRGB.
    def self.oklab(rgb)
      l, m, s = multiply([
        [0.4122214708, 0.5363325363, 0.0514459929],
        [0.2119034982, 0.6806995451, 0.1073969566],
        [0.0883024619, 0.2817188376, 0.6299787005]
      ], rgb).map { |v| Math.cbrt(v) }
      multiply([
        [0.2104542553, 0.7936177850, -0.0040720468],
        [1.9779984951, -2.4285922050, 0.4505937099],
        [0.0259040371, 0.7827717662, -0.8086757660]
      ], [l, m, s])
    end

    def self.oklab_to_linear(lab)
      l, m, s = multiply([
        [1, 0.3963377774, 0.2158037573],
        [1, -0.1055613458, -0.0638541728],
        [1, -0.0894841775, -1.2914855480]
      ], lab).map { |v| v**3 }
      multiply([
        [4.0767416621, -3.3077115913, 0.2309699292],
        [-1.2684380046, 2.6097574011, -0.3413193965],
        [-0.0041960863, -0.7034186147, 1.7076147010]
      ], [l, m, s])
    end

    # Constant Oklab lightness and hue, reducing only chroma. This is a
    # bounded chroma search, not the full CSS local-MINDE algorithm.
    def self.compress_gamut(rgb)
      raise Error, "nonfinite colour" unless rgb.length == 3 && rgb.all?(&:finite?)
      return rgb if in_gamut?(rgb)
      l, a, b = oklab(rgb)
      return [0.0] * 3 if l <= 0
      return [1.0] * 3 if l >= 1
      low, high = 0.0, 1.0
      best = [l**3] * 3
      24.times do
        mid = (low + high) * 0.5
        trial = oklab_to_linear([l, a * mid, b * mid])
        if trial.all? { |v| v.between?(0.0, 1.0) }
          low = mid
          best = trial
        else
          high = mid
        end
      end
      best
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
