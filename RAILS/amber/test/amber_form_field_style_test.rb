# frozen_string_literal: true

require "minitest/autorun"
require "pathname"

# The council's render-led review (amber_3c46f2ef.md, 2026-12-25) found fields
# that vanished into the page: near-black on black, small text, a 4 px corner.
# A field is a light grey tint of the ink, slightly rounded, and its letters
# and placeholder are large enough that iOS does not zoom on focus.
class AmberFormFieldStyleTest < Minitest::Test
  SHEET = Pathname.new(File.expand_path("../app/assets/stylesheets/application.scss", __dir__)).read

  def field_rule
    SHEET[/main#main-content form \.field :is\(.*?\n  \) \{.*?\n  \}/m] or flunk "the shared field rule is gone"
  end

  def test_fields_wear_a_light_grey_tint_of_the_ink
    assert_match(/background-color: color-mix\(in srgb, var\(--text\) 10%, var\(--bg\)\)/, field_rule)
  end

  def test_fields_have_a_slight_radius
    assert_includes field_rule, "border-radius: var(--radius-small)"
  end

  def test_field_letters_are_large_enough_not_to_zoom_on_focus
    assert_includes field_rule, "font-size: calc(var(--text-base) * 1.125)"
  end

  def test_the_placeholder_is_legible_and_as_large_as_the_text
    assert_match(/::placeholder \{[^}]*color: color-mix\(in srgb, var\(--text\) 60%, var\(--bg\)\)[^}]*font-size: inherit/m, SHEET)
  end

  def test_the_plain_form_and_input_classes_share_the_radius
    assert_match(/\.form input,\s*\.form select,\s*\.form textarea \{[^}]*border-radius: var\(--radius-small\)/m, SHEET)
    assert_match(/\.input \{[^}]*border-radius: var\(--radius-small\)/m, SHEET)
  end
end
