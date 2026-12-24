# frozen_string_literal: true

require "minitest/autorun"

# The storefront's ink follows the dark palette, so its paper has to. A surface
# painted white by hand once left the delivery price at 1.21:1 on the default
# theme.
class StorefrontSurfaceContractTest < Minitest::Test
  SHEETS = Dir[File.expand_path("../brgen/app/assets/stylesheets/_brgen_*.scss", __dir__)]
  WHITE = /^\s*background(?:-color)?:\s*(?:#fff(?:fff)?|white|var\(--bol-white\))\s*;/i
  # A heart drawn over a photograph keeps its own disc.
  OVER_MEDIA = /deal_fav/

  def test_marketplace_surfaces_take_the_stores_page_colour
    offenders = SHEETS.flat_map do |path|
      File.read(path, encoding: "UTF-8").scan(/([^{}]+)\{([^{}]*)\}/).filter_map do |selector, body|
        next unless selector.include?("vertical_marketplace") && body.match?(WHITE) && !selector.match?(OVER_MEDIA)

        "#{File.basename(path)}: #{selector.gsub(%r{/\*.*?\*/}m, "").strip.lines.last}"
      end
    end
    assert_empty offenders
  end
end
