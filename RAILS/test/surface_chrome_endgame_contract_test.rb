# frozen_string_literal: true

require "minitest/autorun"
require_relative "support/stylesheet_modules"

# One stylesheet per app, operator 2026-10-28: the former partials live in
# application.scss between module comments, and StylesheetModules slices them
# back out. The endgame include has to stay the last rule of its module and the
# module has to sit after the late feature rules, or the chrome reset it
# performs would land before the chrome it resets.
class SurfaceChromeEndgameContractTest < Minitest::Test
  include StylesheetModules

  ROOT = File.expand_path("..", __dir__)

  def source(path)
    File.read(File.join(ROOT, path), encoding: "UTF-8")
  end

  def test_brgen_endgame_is_after_late_playlist_marketplace_and_messenger_rules
    # brgen is split into @use partials; stylesheet_source joins them in cascade order.
    app = stylesheet_source("brgen")
    endpoint = stylesheet_module("brgen", "brgen_shared_overrides")

    [".playlist_home_header {", ".playlist_track_card_art {", ".playlist_transport_bar {",
     "body.vertical_messenger #new_message", "body.vertical_marketplace .bol_market_hero {"].each do |selector|
      assert_includes app, selector
    end

    # The partial file keeps its closing module comment; a comment is not a rule.
    assert_match(%r{\n@include endgame\.brgen;\s*(?://[^\n]*\s*)*\z}, endpoint,
                 "the endgame include must remain the module's last rule")
    assert_operator app.rindex("module: brgen_shared_overrides"), :>,
                    app.rindex(".playlist_home_header {"),
                    "the overrides module must load after the late playlist, marketplace and messenger rules"
  end

  def test_amber_endgame_is_after_late_luxury_and_messenger_rules
    app = application_scss("amber")
    endpoint = stylesheet_module("amber", "amber_shared_overrides")

    [".feed_card {", ".amber_editorial_nav{", ".amber_messenger_composer textarea,.amber_messenger_composer select",
     'body[data-surface="luxury"] .item_card__wardrobe {'].each do |selector|
      assert_includes app, selector
    end

    assert_match(/\n\s*@include endgame\.amber;\s*\z/, endpoint,
                 "the endgame include must remain the module's last rule")
    assert_operator app.rindex("module: amber_shared_overrides"), :>,
                    app.rindex(".feed_card {"),
                    "the overrides module must load after the late luxury and messenger rules"
  end

  def test_endgame_file_has_no_shadow_or_important_vetoes
    source = %w[_surface_chrome_endgame.scss _surface_chrome_minimal.scss]
             .map { |name| source("__shared/app/assets/stylesheets/#{name}") }.join("\n")
    # Resetting to none is how the endpoint flattens earlier chrome; any other
    # value is a shadow. One exception, and it is a state rather than chrome:
    # the rejected-field ring is drawn inside the field's own box, so it needs
    # no border to exist and cannot replace the focus ring the way a second
    # outline would.
    shadows = source.scan(/box-shadow:\s*([^;]+);/).flatten.map(&:strip).reject { |value| value == "none" }
    assert_equal [ "inset 0 0 0 2px var(--danger)" ], shadows.uniq
    refute_includes source, "!important"
  end
end
