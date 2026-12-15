# frozen_string_literal: true

require "test_helper"

# The swatch stands in for a missing photograph, so it is the garment's own
# colour and carries the item's initial over it. One ink cannot serve ten
# colours: against --text (#333333) charcoal measured 1.21, navy 1.36, tortoise
# 2.26 and terracotta 3.42, all under the 4.5 floor for the 18px name they
# carry, while the note beside the rule said the swatches were "chosen light
# enough to carry it".
#
# The map in ApplicationHelper now pairs each swatch with an ink, and the pairs
# are measured here with WCAG 2.2 relative luminance rather than restated:
# ratios written into the helper by hand would be numbers nobody recomputes.
class WardrobeSwatchInkTest < ActiveSupport::TestCase
  include ApplicationHelper

  FLOOR = 4.5

  # One colour word per branch, plus a word matching nothing so the default
  # pair is covered too.
  COLOURS = %w[navy charcoal ivory blush sage terracotta camel nude tortoise brown burgundy red orange yellow green blue purple pink beige grey chartreuse].freeze

  # WCAG 2.2: decode each sRGB channel, weight it, then (L1 + 0.05) / (L2 + 0.05).
  def contrast_ratio(a, b)
    light, dark = [ luminance(a), luminance(b) ].minmax.reverse
    (light + 0.05) / (dark + 0.05)
  end

  def luminance(hex)
    digits = hex.delete_prefix("#")
    digits = digits.chars.map { |c| c * 2 }.join if digits.length == 3
    raise ArgumentError, "not a hex colour: #{hex}" unless digits.match?(/\A\h{6}\z/)

    channels = digits.scan(/../).map do |pair|
      c = pair.to_i(16) / 255.0
      c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055)**2.4
    end
    channels.zip([ 0.2126, 0.7152, 0.0722 ]).sum { |c, w| c * w }
  end

  test "the contrast measure matches the WCAG reference pairs" do
    assert_in_delta 21.0, contrast_ratio("#000000", "#ffffff"), 0.01
    assert_in_delta 4.54, contrast_ratio("#767676", "#ffffff"), 0.01
    assert_in_delta 1.0, contrast_ratio("#abc", "#aabbcc"), 0.001
  end

  test "every swatch carries an ink that clears the floor" do
    COLOURS.each do |colour|
      swatch = wardrobe_color_swatch(colour)
      ink = wardrobe_swatch_ink(colour)
      ratio = contrast_ratio(swatch, ink)

      assert_operator ratio, :>=, FLOOR,
                      "#{colour}: #{ink} on #{swatch} is #{ratio.round(2)}, under #{FLOOR}"
    end
  end

  # The pair is chosen, not merely adequate: an ink that clears the floor while
  # the other one clears it by more is the wrong half of the map.
  test "each swatch takes whichever ink sits further from it" do
    COLOURS.each do |colour|
      swatch = wardrobe_color_swatch(colour)
      chosen = wardrobe_swatch_ink(colour)
      other = chosen == "#111111" ? "#ffffff" : "#111111"

      assert_operator contrast_ratio(swatch, chosen), :>=,
                      contrast_ratio(swatch, other),
                      "#{colour}: #{other} reads better on #{swatch} than the #{chosen} the map picks"
    end
  end

  # Both readers come off one map, so a colour added to the swatch list cannot
  # arrive without an ink.
  test "the two readers agree on the same entry" do
    COLOURS.each do |colour|
      assert_equal [ wardrobe_color_swatch(colour), wardrobe_swatch_ink(colour) ],
                   wardrobe_swatch_pair(colour)
    end
  end
end
