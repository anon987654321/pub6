# frozen_string_literal: true

require "digest"
require_relative "hd"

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
