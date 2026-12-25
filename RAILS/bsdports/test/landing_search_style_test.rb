# frozen_string_literal: true

require "minitest/autorun"
require "pathname"

# The council's render-led review (bsdports_f57b7d07.md, 2026-12-25) found one
# search field drawn two ways: a black-outlined pill on the front page and a
# grey rectangle on /ports, with the front page's placeholder clipped to
# "Search name or categor" by its button. The front page wears the same field:
# a light grey tint of the ink, slightly rounded, no outline, and at phone
# width the button takes its own row so the placeholder fits.
class LandingSearchStyleTest < Minitest::Test
  SHEET = Pathname.new(File.expand_path("../app/assets/stylesheets/application.scss", __dir__)).read

  def landing_form
    SHEET[/\.ports_landing \.search_form \{.*?\n  \}/m] or flunk "the landing search rule is gone"
  end

  def test_the_landing_field_is_the_grey_tint_with_a_slight_radius_and_no_outline
    assert_match(/background: color-mix\(in srgb, var\(--text\) 10%, var\(--bg\)\)/, landing_form)
    assert_includes landing_form, "border-radius: var(--radius-small)"
    refute_match(/border: 1px solid/, landing_form)
  end

  def test_the_button_takes_its_own_row_at_phone_width
    assert_match(/\.ports_landing \.search_form \{\s*grid-template-columns: minmax\(0, 1fr\);/, SHEET)
    assert_match(/@media \(min-width: 30em\) \{\s*\.ports_landing \.search_form \{\s*grid-template-columns: minmax\(0, 1fr\) auto;/, SHEET)
  end
end
