# frozen_string_literal: true

require "test_helper"

# --amber-muted is the app's secondary ink: the sign-in lead, the magic-link
# button, every timestamp, byline and chip. It was #665f69, which measured 6.17
# on the white paper and 5.36 on the #efefef background it also sits on, against
# the 7.0 that Shared::FrontendLawSet::ACCESSIBILITY declares for normal text.
# Nothing measured it: the shared instrument reads the token pairs in
# MASTER/data/design.yml, and this palette lives in the app's own stylesheet.
#
# The pairs are measured here rather than restated, so a later tone change has
# to clear the same floor the dark values already cleared.
class MutedInkContrastTest < ActiveSupport::TestCase
  FLOOR = 7.0

  SOURCE = "app/assets/stylesheets/application.scss"
  LIGHT_SELECTOR = 'body[data-surface="luxury"] {'
  DARK_SELECTOR = ':root[data-theme="dark"] body[data-surface="luxury"] {'

  # The three papers the muted ink is set on, and the dark pair.
  LIGHT_SURFACES = %w[#ffffff #efefef #f2f2f2].freeze
  DARK_SURFACES = %w[#000000 #1a1a1a].freeze

  def contrast_ratio(a, b)
    light, dark = [ luminance(a), luminance(b) ].minmax.reverse
    (light + 0.05) / (dark + 0.05)
  end

  def luminance(hex)
    digits = hex.delete_prefix("#")
    digits = digits.chars.map { |c| c * 2 }.join if digits.length == 3
    raise ArgumentError, "not a hex colour: #{hex}" unless digits.match?(/\A\h{6}\z/)

    digits.scan(/../).map { |pair| channel(pair.to_i(16)) }.zip([ 0.2126, 0.7152, 0.0722 ]).sum { |c, w| c * w }
  end

  def channel(value)
    c = value / 255.0
    c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055)**2.4
  end

  def source = @source ||= File.read(Rails.root.join(SOURCE))

  def light_at
    index = source.index(LIGHT_SELECTOR)
    flunk "#{SOURCE}: no #{LIGHT_SELECTOR} block" unless index
    index
  end

  def dark_at
    index = source.index(DARK_SELECTOR)
    flunk "#{SOURCE}: no #{DARK_SELECTOR} block" unless index
    index
  end

  def muted_ink(from)
    match = source[from..].match(/--amber-muted:\s*(#[0-9a-fA-F]{6});/)
    flunk "#{SOURCE}: no --amber-muted after offset #{from}" unless match
    match[1]
  end

  test "the contrast measure matches the WCAG reference pairs" do
    assert_in_delta 21.0, contrast_ratio("#000000", "#ffffff"), 0.01
    assert_in_delta 4.54, contrast_ratio("#767676", "#ffffff"), 0.01
    assert_in_delta 1.0, contrast_ratio("#abc", "#aabbcc"), 0.001
  end

  test "the light muted ink clears the floor on every paper it sits on" do
    assert_operator light_at, :<, dark_at, "#{SOURCE}: the light block precedes the dark one"
    ink = muted_ink(light_at)

    LIGHT_SURFACES.each do |surface|
      ratio = contrast_ratio(ink, surface)
      assert_operator ratio, :>=, FLOOR, "light --amber-muted #{ink} on #{surface} is #{ratio.round(2)}, under #{FLOOR}"
    end
  end

  test "the dark muted ink clears the floor on the dark papers" do
    ink = muted_ink(dark_at)

    DARK_SURFACES.each do |surface|
      ratio = contrast_ratio(ink, surface)
      assert_operator ratio, :>=, FLOOR, "dark --amber-muted #{ink} on #{surface} is #{ratio.round(2)}, under #{FLOOR}"
    end
  end

  # The auth footer links take the accent at 70% over --text, so the accent's
  # text grade is what decides whether they clear the floor. #985c84 measured
  # 6.90 that way; the grade below is the same hue, darkened.
  test "the auth link ink clears the floor" do
    grade = token(light_at, "accent-text")
    text = token(light_at, "text")
    ink = text.nil? ? nil : mix(grade, text)
    flunk "#{SOURCE}: no --text beside --accent-text" unless ink

    ratio = contrast_ratio(ink, "#ffffff")
    assert_operator ratio, :>=, FLOOR, "auth link ink #{ink} (#{grade} 70% over #{text}) is #{ratio.round(2)}, under #{FLOOR}"
  end

  # A token may point at another (--text: var(--amber-ink)), so follow the chain.
  def token(from, name)
    body = source[from..]
    if (hex = body[/--#{Regexp.escape(name)}:\s*(#[0-9a-fA-F]{6});/, 1])
      hex
    elsif (ref = body[/--#{Regexp.escape(name)}:\s*var\(--([a-z0-9-]+)\)/, 1])
      token(from, ref)
    end
  end

  def mix(accent, text, pct = 0.7)
    a = accent.delete_prefix("#").scan(/../).map { |c| c.to_i(16) }
    t = text.delete_prefix("#").scan(/../).map { |c| c.to_i(16) }
    "#" + a.zip(t).map { |x, y| format("%02x", (x * pct + y * (1 - pct)).round) }.join
  end
end
