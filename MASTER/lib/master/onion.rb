# frozen_string_literal: true

module Master
  # Onion skin: N screenshots of one viewport at 1/N opacity each. What every
  # page shares lands crisp; what drifts ghosts. The spread map is black where
  # all layers agree and bright where they differ, amplified so a one-step
  # drift shows.
  module Onion
    AMPLIFY = 4

    module_function

    def compose(paths, prefix)
      raise ArgumentError, "an onion skin needs at least two layers" if paths.size < 2

      require "vips"
      images = paths.map { |path| rgb(Vips::Image.new_from_file(path)) }
      width = images.map(&:width).min
      height = images.map(&:height).min
      images = images.map { |image| image.crop(0, 0, width, height).cast(:float) }
      mean = images.reduce(:+) / images.size
      spread = images.map { |image| (image - mean).abs }.reduce(:+) / images.size
      onion = "#{prefix}-onion.png"
      spread_path = "#{prefix}-spread.png"
      mean.cast(:uchar).write_to_file(onion)
      (spread * AMPLIFY).cast(:uchar).write_to_file(spread_path)
      { onion:, spread: spread_path, size: [width, height], disagreement: (spread.avg * 100 / 255).round(2) }
    end

    def rgb(image)
      image = image.flatten(background: [0, 0, 0]) if image.has_alpha?
      image.bands < 3 ? image.colourspace(:srgb) : image.extract_band(0, n: 3)
    end
  end
end
