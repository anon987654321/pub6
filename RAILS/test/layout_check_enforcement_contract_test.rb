# frozen_string_literal: true

require "minitest/autorun"
require "ripper"
require "yaml"

class LayoutCheckEnforcementContractTest < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)
  # The design-principle catalogue (law_map) lives beside the Law records it
  # maps, in laws.yml.
  MINIMAL_ENDGAME = File.join(ROOT, "RAILS/__shared/app/assets/stylesheets/_surface_chrome_endgame.scss")
  MINIMAL_MIXIN = File.join(ROOT, "RAILS/__shared/app/assets/stylesheets/_surface_chrome_minimal.scss")
  BSDPORTS_APP = File.join(ROOT, "RAILS/bsdports/app/assets/stylesheets/application.scss")

  def minimal_source
    [File.read(MINIMAL_ENDGAME, encoding: "UTF-8"), File.read(MINIMAL_MIXIN, encoding: "UTF-8")].join("\n")
  end

  def test_ultra_minimal_contract_is_the_last_dialect_pass
    endgame = File.read(MINIMAL_ENDGAME, encoding: "UTF-8")
    # The endgame mixins finish with ultra_minimal, which lives in its own partial.
    assert_includes endgame, '@use "surface_chrome_minimal" as *;'
    source = minimal_source

    assert_includes source, "@mixin ultra_minimal"
    assert_equal 3, source.scan("@include ultra_minimal;").size
    assert_includes source, "font-size: clamp(2rem, 5vw, 3.25rem);"
    assert_includes source, "font-weight: var(--weight-heavy);"
    assert_includes source, "text-transform: none;"
    assert_match(/main#main-content :is\(h2, h3, h4, h5, h6(?:,|\))/, source)
    assert_includes source, "font-size: var(--text-large);"
    assert_includes source, "border: 0;"
    assert_includes source, "body.wscons .tabs .active"
    assert_includes source, "Content boundaries come from placement and whitespace"
    assert_includes source, "main#main-content :where("
    assert_includes source, "box-shadow: none;"
    assert_includes source, "main#main-content .amber-editorial-nav a"
    %w[.feed-post .match .organize-tip .brand .amber-look .amber-editorial-nav .post-show-actions .port-row].each do |selector|
      assert_includes source, selector, "minimal chrome must cover #{selector}"
    end
  end

  # Ultra-minimalism removes decorative rules, not functional controls or
  # visible keyboard affordances.
  def test_ultra_minimal_keeps_controls_and_keyboard_focus
    source = minimal_source

    # $field is every input but the button types, so a submit input keeps
    # its button styling (3efb3bb22b).
    assert_includes source, 'main#main-content :is(#{$field}, select, textarea)'
    # Text fields are borderless; keyboard focus is the shared outline ring.
    focus = Regexp.escape(':is(#{$field}, select, textarea):focus-visible {') +
            '\s*border: 0;\s*outline: var\(--focus-ring\);\s*outline-offset: 2px;\s*\}'
    assert_match Regexp.new(focus), source
    assert_includes source, "body.wscons :is(input, select, textarea, button, .button):focus-visible"

    require_relative "support/stylesheet_modules"
    modules = Class.new { include StylesheetModules }.new
    assert_includes modules.stylesheet_module("brgen", "brgen_shared_overrides"), "@include endgame.brgen;"
    assert_includes modules.stylesheet_module("amber", "amber_shared_overrides"), "@include endgame.amber;"
    assert_includes File.read(BSDPORTS_APP, encoding: "UTF-8"), "@include endgame.bsdports;"
  end

  def test_auto_repeat_tile_grids_can_shrink_below_their_preferred_tile_width
    unsafe = /grid-template-columns\s*:\s*repeat\(\s*auto-(?:fill|fit)\s*,\s*minmax\(\s*(?!min\()\s*(?:var\(\s*--[\w-]+\s*\)|\d+(?:\.\d+)?(?:px|rem|em|ch))\s*,\s*1fr\s*\)/i
    sheets = Dir.glob(File.join(ROOT, "RAILS", "**", "app/assets/stylesheets", "**", "*.{scss,css}"))
    violations = sheets.reject { |sheet_path| sheet_path.match?(%r{/(?:builds|vendor|node_modules)/}) }
                       .flat_map do |sheet_path|
      source = File.read(sheet_path, encoding: "UTF-8")
                   .gsub(%r{/\*.*?\*/}m, "")
                   .gsub(%r{//[^\n]*}, "")
      source.to_enum(:scan, unsafe).map do
        line = source[0...Regexp.last_match.begin(0)].count("\n") + 1
        "#{sheet_path.delete_prefix("#{ROOT}/")}:#{line}"
      end
    end

    assert_empty violations,
                 "auto-repeat tracks must cap the preferred tile width at the available container width:\n  #{violations.join("\n  ")}"
  end

  private

  def find_entry(value, name)
    case value
    when Hash
      return value[name] if value[name].is_a?(Hash)

      value.each_value do |child|
        found = find_entry(child, name)
        return found if found
      end
    when Array
      value.each do |child|
        found = find_entry(child, name)
        return found if found
      end
    end
    nil
  end
end
