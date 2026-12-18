# frozen_string_literal: true

require "minitest/autorun"
require "pathname"

# Two stylesheets style the same text field. The chrome layer loads last and
# sets border: 0 with a flat background at a higher specificity, so it owns the
# surface: any state written in the form component with border-colour or
# background alone is cancelled there. The rejected-field state was written
# that way and rendered nothing, most visibly while the field had focus.
#
# The cascade cannot be observed here — there is no browser in this lane — so
# the test reads the selectors the way the cascade does: the invalid rule must
# extend the surface rule's selector, which can only add specificity, and must
# carry a property the surface rule does not set.
class SharedFieldStateContractTest < Minitest::Test
  ROOT = Pathname.new(File.expand_path("..", __dir__))
  CHROME = ROOT.join("__shared/app/assets/stylesheets/_surface_chrome_minimal.scss")
  ENDGAME = ROOT.join("__shared/app/assets/stylesheets/_surface_chrome_endgame.scss")
  FORMS = ROOT.join("__shared/app/assets/stylesheets/components/_forms.scss")
  INVALID_RING = "box-shadow: inset 0 0 0 2px var(--danger)"
  APPS = %w[amber brgen bsdports].freeze

  def test_the_invalid_state_extends_the_rule_that_owns_the_surface
    surface = rule(CHROME, "background-color: var(--surface)")
    invalid = rule(CHROME, INVALID_RING)

    refute_nil surface, "the chrome layer no longer declares the field surface"
    refute_nil invalid, "the rejected-field ring is not declared where the surface is"

    assert_equal "body", first_compound(surface.first)
    assert invalid.first.start_with?(surface.first),
           "the invalid selector must extend #{surface.first.inspect} so it cannot be outranked by it, got #{invalid.first.inspect}"
  end

  def test_the_invalid_ring_does_not_lean_on_a_border_or_a_background
    invalid = rule(CHROME, INVALID_RING)
    refute_nil invalid

    refute_includes invalid.last, "border-color"
    refute_includes invalid.last, "background"
    assert_includes invalid.first, ":is([aria-invalid=\"true\"], :user-invalid)"
  end

  def test_the_form_component_does_not_restate_the_invalid_state
    forms = FORMS.read

    refute_includes forms, "aria-invalid",
                    "the invalid state has one owner: the layer that owns the surface"
    refute_includes forms, "var(--danger)"
  end

  def test_every_app_loads_the_layer_that_owns_the_surface
    assert_includes ENDGAME.read, '@use "surface_chrome_minimal"'

    APPS.each do |app|
      stylesheets = ROOT.join("#{app}/app/assets/stylesheets")
      text = stylesheets.glob("*.scss").map(&:read).join("\n")
      assert_includes text, "surface_chrome_endgame",
                      "#{app} does not load the shared chrome layer, so its fields lose the surface contract"
    end
  end

  private

  # The selector of the first leaf rule — one with no nested block — whose body
  # contains the marker. Comments are stripped so a note above a rule cannot
  # become part of its selector, and container blocks (@mixin, @media) are
  # skipped because their bodies contain the rules being looked for.
  def rule(path, marker)
    rules(path.read).find { |_selector, body| body.include?(marker) }
  end

  def rules(source)
    source = source.gsub(%r{/\*.*?\*/}m, "").gsub(%r{//[^\n]*}, "")
    found = []
    index = 0

    while (open = source.index("{", index))
      close = matching_brace(source, open)
      boundary = [ source.rindex("}", open), source.rindex(";", open) ].compact.max || -1
      selector = source[(boundary + 1)...open].strip.squeeze(" ")
      body = source[(open + 1)...close]
      found << [ selector, body ] unless body.include?("{")
      index = open + 1
    end

    found
  end

  def matching_brace(source, open)
    depth = 0
    index = open
    while index < source.length
      depth += 1 if source[index] == "{"
      depth -= 1 if source[index] == "}"
      return index if depth.zero?

      index += 1
    end
    raise ArgumentError, "unbalanced braces after offset #{open}"
  end

  def first_compound(selector)
    selector.split(/[\s>+~]+/).first
  end
end
