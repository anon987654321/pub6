# frozen_string_literal: true

require "digest"
require_relative "spectral"

module Postpro
  # Pixel-statistics diagnostics only. This deliberately does not claim to
  # assess composition, focus, intent, or semantic quality.
  module QualityAnalyzer
    # `luminance` is linear-light 0..1, never gamma-encoded sRGB.
    def self.report(luminance:, rgb_samples: nil)
      values = Array(luminance).map { |value| Float(value) }.select(&:finite?).map { |v| v.clamp(0.0, 1.0) }
      raise ArgumentError, "luminance samples must not be empty" if values.empty?

      sorted = values.sort
      mean = values.sum / values.length
      p01, p10, p50, p90, p99 = [1, 10, 50, 90, 99].map { |p| percentile(sorted, p) }
      {
        sample_count: values.length,
        exposure: {
          mean_luminance: mean, p01:, p99:,
          clipped_highlights_pct: percentage(values.count { |v| v >= 0.99 }, values.length),
          clipped_shadows_pct: percentage(values.count { |v| v <= 0.01 }, values.length),
          exposure_bias_stops: exposure_bias(mean)
        },
        tonal: {
          histogram_spread: p90 - p10, black_point: p01, median: p50, white_point: p99,
          # Each ratio is variance normalized to the maximum possible variance
          # within the 0.25-wide shadow/highlight band. Missing samples stay nil.
          shadow_detail_ratio: detail_ratio(values.select { |v| v < 0.25 }),
          highlight_detail_ratio: detail_ratio(values.select { |v| v > 0.75 })
        },
        contrast: { rms_contrast: Math.sqrt(variance(values)) },
        colour: colour_report(rgb_samples),
        not_assessed: %i[composition focus_quality subject_expression simplicity],
      }
    end

    # Downsample before extracting pixels so reports have a fixed upper
    # cost independent of source resolution. This reports measurable pixel
    # properties, not photographic intent or semantic quality.
    def self.report_image(image, max_dimension: 128)
      raise ArgumentError, "image must respond to thumbnail_image" unless image.respond_to?(:thumbnail_image)
      size = Integer(max_dimension)
      raise ArgumentError, "max_dimension must be between 8 and 512" unless size.between?(8, 512)

      sample = image.thumbnail_image(size, height: size, size: :down).colourspace("srgb").cast("uchar")
      sample = if sample.bands == 1
                 sample.bandjoin([sample, sample])
               elsif sample.bands == 2
                 first = sample.extract_band(0)
                 second = sample.extract_band(1)
                 first.bandjoin([second, first])
               elsif sample.bands > 3
                 sample.extract_band(0, n: 3)
               else
                 sample
               end
      bytes = sample.write_to_memory.unpack("C*")
      raise ArgumentError, "sample image contained no pixels" if bytes.empty? || (bytes.length % 3) != 0

      rgb = bytes.each_slice(3).map { |r, g, b| [r / 255.0, g / 255.0, b / 255.0] }
      luminance = linear_luminance(rgb)
      report(luminance:, rgb_samples: rgb).merge(
        dimensions: [image.width, image.height],
        sample_dimensions: [sample.width, sample.height],
        sampling: "uniform thumbnail; decoded-sRGB linear-light CIE 1931 luminance",
      )
    end

    # CIEDE2000 colour difference for two CIELAB triples. Inputs must use
    # the same observer and reference white; this method does not adapt whites.
    def self.delta_e_2000(lab1, lab2)
      left, right = validated_cielab_pair(lab1, lab2)
      l1, _a1, _b1, l2, _a2, _b2, c1p, c2p, h1p, h2p = cielab_geometry(left, right)

      delta_l = l2 - l1
      delta_c = c2p - c1p
      delta_h = cie_delta_hue(c1p, c2p, h1p, h2p)
      delta_h_term = 2.0 * Math.sqrt(c1p * c2p) * Math.sin(delta_h * Math::PI / 360.0)

      mean_l = (l1 + l2) / 2.0
      mean_c = (c1p + c2p) / 2.0
      mean_h = cie_mean_hue(c1p, c2p, h1p, h2p)

      _t, _rotation_c, scale_l, scale_c, scale_h, rotation_t = cie_adjustments(mean_l, mean_c, mean_h)

      l_term = delta_l / scale_l
      c_term = delta_c / scale_c
      h_term = delta_h_term / scale_h
      Math.sqrt(l_term**2 + c_term**2 + h_term**2 + rotation_t * c_term * h_term)
    end

    def self.validated_cielab_pair(lab1, lab2)
      left = Array(lab1)
      right = Array(lab2)
      valid_values = (left + right).all? do |value|
        value.is_a?(Numeric) && !value.is_a?(Complex) && value.finite?
      end
      unless left.length == 3 && right.length == 3 && valid_values
        raise ArgumentError, "CIEDE2000 needs two finite numeric CIELAB triples"
      end

      [left, right]
    end

    def self.cielab_geometry(left, right)
      l1, a1, b1 = left.map(&:to_f)
      l2, a2, b2 = right.map(&:to_f)
      c1 = Math.hypot(a1, b1)
      c2 = Math.hypot(a2, b2)
      c_bar = (c1 + c2) / 2.0
      c_bar7 = c_bar**7
      g = 0.5 * (1.0 - Math.sqrt(c_bar7 / (c_bar7 + 25.0**7)))
      a1p = (1.0 + g) * a1
      a2p = (1.0 + g) * a2
      c1p = Math.hypot(a1p, b1)
      c2p = Math.hypot(a2p, b2)
      hue = ->(a, b) { (Math.atan2(b, a) * 180.0 / Math::PI) % 360.0 }
      h1p = c1p.zero? ? 0.0 : hue.call(a1p, b1)
      h2p = c2p.zero? ? 0.0 : hue.call(a2p, b2)

      [l1, a1, b1, l2, a2, b2, c1p, c2p, h1p, h2p]
    end

    def self.cie_delta_hue(c1p, c2p, h1p, h2p)
      if c1p * c2p == 0.0
        0.0
      else
        difference = h2p - h1p
        difference -= 360.0 if difference > 180.0
        difference += 360.0 if difference < -180.0
        difference
      end
    end

    def self.cie_mean_hue(c1p, c2p, h1p, h2p)
      if c1p * c2p == 0.0
        h1p + h2p
      elsif (h1p - h2p).abs <= 180.0
        (h1p + h2p) / 2.0
      elsif (h1p + h2p) < 360.0
        (h1p + h2p + 360.0) / 2.0
      else
        (h1p + h2p - 360.0) / 2.0
      end
    end

    def self.cie_adjustments(mean_l, mean_c, mean_h)
      radians = Math::PI / 180.0
      t = 1.0 - 0.17 * Math.cos((mean_h - 30.0) * radians) +
        0.24 * Math.cos(2.0 * mean_h * radians) +
        0.32 * Math.cos((3.0 * mean_h + 6.0) * radians) -
        0.20 * Math.cos((4.0 * mean_h - 63.0) * radians)
      delta_theta = 30.0 * Math.exp(-(((mean_h - 275.0) / 25.0)**2))
      mean_c7 = mean_c**7
      rotation_c = 2.0 * Math.sqrt(mean_c7 / (mean_c7 + 25.0**7))
      scale_l = 1.0 + (0.015 * (mean_l - 50.0)**2) /
        Math.sqrt(20.0 + (mean_l - 50.0)**2)
      scale_c = 1.0 + 0.045 * mean_c
      scale_h = 1.0 + 0.015 * mean_c * t
      rotation_t = -Math.sin(2.0 * delta_theta * radians) * rotation_c

      [t, rotation_c, scale_l, scale_c, scale_h, rotation_t]
    end

    # Compare aligned images only. Different dimensions are refused rather
    # than silently cropped or resampled into a false match. Both images pass
    # through the same libvips sRGB-to-Lab conversion and uniform thumbnail.
    def self.compare_images(reference, actual, max_dimension: 128)
      unless reference.width == actual.width && reference.height == actual.height
        raise ArgumentError, "reference and actual images must have identical dimensions"
      end

      size = Integer(max_dimension)
      raise ArgumentError, "max_dimension must be between 8 and 512" unless size.between?(8, 512)
      reference_lab = lab_thumbnail(reference, size)
      actual_lab = lab_thumbnail(actual, size)
      unless reference_lab.width == actual_lab.width && reference_lab.height == actual_lab.height
        raise ArgumentError, "reference and actual thumbnails do not align"
      end

      reference_pixels = reference_lab.write_to_memory.unpack("f*").each_slice(3)
      actual_pixels = actual_lab.write_to_memory.unpack("f*").each_slice(3)
      sorted = compare_pixel_deltas(reference_pixels, actual_pixels)
      {
        method: "CIEDE2000",
        colour_space: "libvips CIELAB from sRGB",
        sample_count: sorted.length,
        mean_delta_e_2000: sorted.sum / sorted.length,
        median_delta_e_2000: percentile(sorted, 50),
        p95_delta_e_2000: percentile(sorted, 95),
        max_delta_e_2000: sorted.last,
        dimensions: [reference.width, reference.height],
        sample_dimensions: [reference_lab.width, reference_lab.height],
      }
    end

    def self.compare_pixel_deltas(reference_pixels, actual_pixels)
      differences = reference_pixels.zip(actual_pixels).map do |left, right|
        delta_e_2000(left, right)
      end
      raise ArgumentError, "image comparison produced no colour samples" if differences.empty?

      differences.sort
    end

    def self.lab_thumbnail(image, max_dimension)
      sample = image.thumbnail_image(max_dimension, height: max_dimension, size: :down)
                     .colourspace("srgb").cast("uchar")
      sample = if sample.bands <= 2
                 grey = sample.extract_band(0)
                 grey.bandjoin([grey, grey])
               elsif sample.bands > 3
                 sample.extract_band(0, n: 3)
               else
                 sample
               end
      sample.colourspace("lab").cast("float")
    end
    private_class_method :lab_thumbnail

    def self.linear_luminance(samples)
      samples.map do |red, green, blue|
        0.2126 * HD.srgb_to_linear(red) +
          0.7152 * HD.srgb_to_linear(green) +
          0.0722 * HD.srgb_to_linear(blue)
      end
    end
    private_class_method :linear_luminance

    def self.percentile(sorted, percent)
      return 0.0 if sorted.empty?
      position = (sorted.length - 1) * percent / 100.0
      low = position.floor
      high = position.ceil
      sorted[low] + (sorted[high] - sorted[low]) * (position - low)
    end
    private_class_method :percentile

    def self.variance(values)
      return 0.0 if values.empty?
      mean = values.sum / values.length
      values.sum { |v| (v - mean)**2 } / values.length
    end
    private_class_method :variance

    DETAIL_MAX_VARIANCE = (0.25**2) / 4.0

    def self.detail_ratio(values)
      return if values.empty?

      (variance(values) / DETAIL_MAX_VARIANCE).clamp(0.0, 1.0)
    end
    private_class_method :detail_ratio

    def self.percentage(count, total)
      count.to_f * 100.0 / total
    end
    private_class_method :percentage

    def self.exposure_bias(mean)
      return 0.0 if mean <= 0.0 || mean >= 1.0
      (Math.log2(0.5 / mean)).clamp(-2.0, 2.0)
    end
    private_class_method :exposure_bias

    def self.colour_report(samples)
      return { available: false, reason: "RGB samples not supplied" } unless samples
      pixels = Array(samples)
      valid = pixels.select { |pixel| pixel.is_a?(Array) && pixel.length >= 3 && pixel.first(3).all? { |v| v.is_a?(Numeric) && v.finite? } }
      return { available: false, reason: "no valid RGB samples" } if valid.empty?

      chroma = valid.map do |r, g, b, *|
        r, g, b = [r, g, b].map { |v| v.clamp(0.0, 1.0) }
        [r - g, r - b]
      end
      { available: true, sample_count: valid.length,
        mean_rg: chroma.sum { |v| v[0] } / chroma.length,
        mean_rb: chroma.sum { |v| v[1] } / chroma.length }
    end
    private_class_method :colour_report
  end
end

module Postpro
  # Minimal, reviewable proposals; this module never edits pixels itself.
  module CorrectionProposer
    def self.propose(report, constraints: {})
      exposure = report.fetch(:exposure)
      tonal = report.fetch(:tonal)
      contrast = report.fetch(:contrast)
      max_stops = Float(constraints.fetch(:max_exposure_stops, 1.0)).abs.clamp(0.0, 2.0)
      proposals = {}

      bias = Float(exposure.fetch(:exposure_bias_stops))
      proposals[:exposure_bias_stops] = bias.clamp(-max_stops, max_stops) if bias.abs > 0.15

      curve = {}
      shadow = tonal.fetch(:shadow_detail_ratio)
      highlight = tonal.fetch(:highlight_detail_ratio)
      if !shadow.nil? && Float(shadow) < 0.35
        curve[:shadow_lift] = (0.35 - Float(shadow)).clamp(0.0, 0.25)
      end
      if !highlight.nil? && Float(highlight) < 0.35
        curve[:highlight_rolloff] = (0.35 - Float(highlight)).clamp(0.0, 0.25)
      end
      proposals[:tone_curve] = curve unless curve.empty?

      if Float(contrast.fetch(:rms_contrast)) < 0.18 &&
         Float(exposure.fetch(:clipped_highlights_pct)) < 0.5 &&
         Float(exposure.fetch(:clipped_shadows_pct)) < 0.5
        proposals[:s_curve_strength] = ((0.18 - contrast[:rms_contrast]) / 0.18).clamp(0.0, 0.5)
      end

      proposals[:not_addressed] = report.fetch(:not_assessed, %i[composition focus_quality subject_expression])
      proposals[:requires_operator_review] = true
      proposals
    end
  end
end

# A take must stay a grade of its source, judged on what a colourist protects
# rather than on whether the palette moved, since moving it is often the point
# of a look. Measured against the source at TAKE_PROBE_EDGE px, every take must
# keep the source's shapes, keep its black and white points (no more than
# TAKE_MAX_CLIP of the frame newly blown or crushed) and keep at least half its
# tonal spread. Colour may move within the look's own budget: how far overall
# colourfulness may rise, how far neutral greys may be tinted (mean C*), and how
# far skin may turn in hue, which is held tightest, as a colourist holds it on
# the skin-tone line. A take that drains colour on purpose (black and white,
# toned) is judged on shapes and tones alone. Every bound is relative to the
# source, so a low-key photograph is judged against its own darkness; the fixed
# brightness window this replaced refused every faithful grade of one. Default
# budgets sit at the 90th percentile of the light takes of nine photographs
# (2026-10-27): chroma 1.8x, neutral C* 10.4, skin 17.6 degrees, which is how far
# an ordinary film grade moves them. The heavy takes testers called destroyed ran
# 6.7x, 58.6 and 90.8 at the same percentile. Colourfulness is judged only where
# the source has colour to compare against; a grey source is all neutral.
TAKE_PROBE_EDGE = 512.0
TAKE_MIN_STRUCTURE = 0.5
TAKE_MAX_CLIP = 0.05
TAKE_MIN_SPREAD_RATIO = 0.5
TAKE_TONED_CHROMA = 0.6
TAKE_BUDGET = { chroma: 1.8, neutral: 10.0, skin: 18.0 }.freeze
# A named look tints neutrals and lifts colour by design, as its stock and print do.
LOOK_BUDGET = { chroma: 2.2, neutral: 16.0, skin: 22.0 }.freeze
TAKE_MIN_SOURCE_CHROMA = 4.0
# Colourfulness is measured against at least this mean C*, so a frame that is
# mostly grey wall does not turn a modest tint into a tenfold rise.
TAKE_CHROMA_FLOOR = 10.0
# Looks whose point is a new palette get more of it; skin still has a ceiling.
LOOK_BUDGETS = {
  day_for_night: { chroma: 2.6, neutral: 30.0, skin: 30.0 },
  cross_process: { chroma: 2.8, neutral: 18.0, skin: 25.0 },
  # Tungsten stocks on a daylight frame go cool and magenta-blue by design.
  tokyo_night: { chroma: 3.4, neutral: 50.0, skin: 26.0 },
  neon_night: { chroma: 3.0, neutral: 34.0, skin: 24.0 },
  infrared_look: { chroma: 2.0, neutral: 16.0, skin: 40.0 },
  technicolor_3strip: { chroma: 2.6, neutral: 12.0, skin: 22.0 },
  golden_age: { chroma: 2.6, neutral: 18.0, skin: 22.0 },
  # A toning process: blue neutrals are its point, and skin goes blue with them.
  cyanotype_look: { chroma: 3.0, neutral: 40.0, skin: 90.0 },
  magic_hour: { chroma: 2.6, neutral: 16.0, skin: 22.0 },
  blockbuster: { chroma: 2.4, neutral: 28.0, skin: 22.0 },
  cinematic: { chroma: 2.4, neutral: 26.0, skin: 22.0 },
}.freeze

# A look's own budget only ever widens the baseline it starts from.
def take_budget(look)
  base = look ? LOOK_BUDGET : TAKE_BUDGET
  base.merge(LOOK_BUDGETS.fetch(look&.to_sym, {})) { |_key, floor, own| [floor, own].max }
end

def check_take_survives!(take, source, look = nil)
  problems = take_problems(take_readings(source, take), take_budget(look))
  return if problems.empty?

  raise ArgumentError, "take refused: #{problems.join(", ")}"
end

def take_problems(readings, budget = TAKE_BUDGET)
  problems = []
  problems << format("structure %.2f", readings[:structure]) if readings[:structure] < TAKE_MIN_STRUCTURE
  problems << format("clipping +%.1f%%", 100 * readings[:clip]) if readings[:clip] > TAKE_MAX_CLIP
  problems << format("spread %.2fx", readings[:spread]) if readings[:spread] < TAKE_MIN_SPREAD_RATIO
  problems.concat(palette_problems(readings, budget))
end

def palette_problems(readings, budget)
  return [] if readings[:chroma] && readings[:chroma] < TAKE_TONED_CHROMA

  problems = []
  problems << format("colour %.1fx", readings[:chroma]) if readings[:chroma].to_f > budget[:chroma]
  problems << format("neutrals tinted C* %.0f", readings[:neutral]) if readings[:neutral].to_f > budget[:neutral]
  problems << format("skin turned %.0f deg", readings[:skin]) if readings[:skin].to_f > budget[:skin]
  problems
end

# Readings of a take against its source: edge-map correlation for structure,
# then palette, clipping and spread. Colour is read on a light blur, so grain
# counts as texture and not as a change of palette.
def take_readings(source, take)
  before = take_probe(source)
  after = take_probe(take)
  after = after.resize(before.width.to_f / after.width, vscale: before.height.to_f / after.height)
  {
    structure: edge_correlation(before, after),
    clip: take_extremes(after) - take_extremes(before),
    spread: take_spread(after) / [take_spread(before), 1.0].max,
  }.merge(take_palette(before.gaussblur(2), after.gaussblur(2)))
end

def take_probe(image)
  rgb = rgb_bands(image).cast(:uchar).copy(interpretation: :srgb)
  rgb.resize(TAKE_PROBE_EDGE / [rgb.width, rgb.height].max).copy_memory
end

def take_luma(image) = image.colourspace(:b_w).extract_band(0).cast(:float)

def edge_correlation(before, after)
  left = take_luma(before).sobel.cast(:float)
  right = take_luma(after).sobel.cast(:float)
  spread = left.deviate * right.deviate
  return 1.0 if spread.zero?

  ((left * right).avg - (left.avg * right.avg)) / spread
end

def take_extremes(image)
  luma = take_luma(image)
  ((luma >= 250).avg + (luma <= 5).avg) / 255.0
end

# A float, because the ratio of two integer spreads divided to zero for every
# take with less spread than its source.
def take_spread(image)
  luma = take_luma(image).cast(:uchar)
  (luma.percent(95) - luma.percent(5)).to_f
end

# Overall chroma ratio; the mean C* a take gives what was neutral grey in the
# source; and the mean hue turn over what was skin. Neutral and skin read nil
# when too little of the frame holds either for the number to mean anything.
SKIN_LAB_HUE = (20.0..75.0)
SKIN_LAB_CHROMA = (8.0..55.0)
SKIN_LAB_LIGHTNESS = (25.0..92.0)
NEUTRAL_CHROMA = 6.0

def take_palette(before, after)
  lightness, chroma_before, hue_before = before.colourspace(:lch).bandsplit
  _, chroma_after, hue_after = after.colourspace(:lch).bandsplit
  {
    chroma: chroma_before.avg < TAKE_MIN_SOURCE_CHROMA ? nil : chroma_after.avg / [chroma_before.avg, TAKE_CHROMA_FLOOR].max,
    neutral: masked_mean(chroma_after, chroma_before < NEUTRAL_CHROMA, 0.02),
    skin: masked_mean(hue_turn(hue_before, hue_after), skin_tones(lightness, chroma_before, hue_before), 0.01),
  }
end

def skin_tones(lightness, chroma, hue)
  [[hue, SKIN_LAB_HUE], [chroma, SKIN_LAB_CHROMA], [lightness, SKIN_LAB_LIGHTNESS]]
    .map { |band, range| (band > range.first) & (band < range.last) }.reduce(:&)
end

def hue_turn(before, after)
  turn = (before - after).abs
  (turn > 180).ifthenelse(turn * -1 + 360, turn)
end

# The mean of `values` over a 0/255 mask, or nil below `min_share` of the frame.
def masked_mean(values, mask, min_share)
  share = mask.avg / 255.0
  return if share < min_share

  (values * (mask / 255)).avg / share
end
