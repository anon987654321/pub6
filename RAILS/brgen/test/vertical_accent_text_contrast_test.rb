# frozen_string_literal: true

require "test_helper"

# The auth footer links paint the accent at 70% over --text. Six of the seven
# vertical accents measured 5.12 to 5.79 on white that way, under the 7.0 the
# frontend law set declares for normal text, and leaning the mix further cannot
# reach it: at 50/50 — where the accent is no longer an accent — they only reach
# 6.67 to 6.85. So each vertical carries a text grade, and this measures it.
class VerticalAccentTextContrastTest < ActiveSupport::TestCase
  FLOOR = 7.0
  TOKENS = File.expand_path("../../__shared/app/assets/stylesheets/_dialect_tokens.scss", __dir__)
  TEXT = "#333333"
  PAPER = "#ffffff"
  # Takeaway's auth surface paints #efefef rather than the white paper, so its
  # grade is measured on the paper it actually sits on.
  PAPERS = { "takeaway" => "#efefef" }.freeze
  # On the dark paper the accent lightens instead of darkening, and --text is #e7e9ea.
  DARK_TEXT = "#e7e9ea"
  DARK_PAPERS = { "takeaway" => "#16181c" }.freeze
  DARK_PAPER = "#000000"

  def contrast_ratio(a, b)
    light, dark = [ luminance(a), luminance(b) ].minmax.reverse
    (light + 0.05) / (dark + 0.05)
  end

  def luminance(hex)
    hex.delete_prefix("#").scan(/../).map { |pair| channel(pair.to_i(16)) }.zip([ 0.2126, 0.7152, 0.0722 ]).sum { |c, w| c * w }
  end

  def channel(value)
    c = value / 255.0
    c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055)**2.4
  end

  # Each entry is (accent, hover, light, ink, text): the fifth is the grade.
  def grades
    @grades ||= File.read(TOKENS).scan(/^\s+(\w+): \(([^)]*)\)/).to_h do |name, values|
      [ name, values.split(",").map(&:strip) ]
    end
  end

  def link_ink(grade, pct = 0.7, text = TEXT)
    a = grade.delete_prefix("#").scan(/../).map { |c| c.to_i(16) }
    t = text.delete_prefix("#").scan(/../).map { |c| c.to_i(16) }
    "#" + a.zip(t).map { |x, y| format("%02x", (x * pct + y * (1 - pct)).round) }.join
  end

  test "the contrast measure matches the WCAG reference pairs" do
    assert_in_delta 21.0, contrast_ratio("#000000", "#ffffff"), 0.01
    assert_in_delta 4.54, contrast_ratio("#767676", "#ffffff"), 0.01
  end

  test "every vertical carries a text grade" do
    assert_predicate grades, :any?, "#{TOKENS}: no vertical accents parsed"

    grades.each do |name, values|
      assert_equal 6, values.length, "#{name}: expected six values, got #{values.length}"
    end
  end

  test "every vertical's link ink clears the floor on the paper it paints" do
    grades.each do |name, values|
      paper = PAPERS.fetch(name, PAPER)
      ink = link_ink(values[4])
      ratio = contrast_ratio(ink, paper)

      assert_operator ratio, :>=, FLOOR, "#{name}: #{values[4]} at 70% over #{TEXT} on #{paper} is #{ratio.round(2)}, under #{FLOOR}"
    end
  end

  test "every vertical's link ink clears the floor on the dark paper" do
    grades.each do |name, values|
      paper = DARK_PAPERS.fetch(name, DARK_PAPER)
      ink = link_ink(values[5], 0.7, DARK_TEXT)
      ratio = contrast_ratio(ink, paper)

      assert_operator ratio, :>=, FLOOR, "#{name}: #{values[5]} at 70% over #{DARK_TEXT} on #{paper} is #{ratio.round(2)}, under #{FLOOR}"
    end
  end
end
