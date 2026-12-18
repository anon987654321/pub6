# frozen_string_literal: true

require "minitest/autorun"
require_relative "support/stylesheet_modules"

class ChromeAuditFlatContractTest < Minitest::Test
  include StylesheetModules
  ROOT = File.expand_path("..", __dir__)

  def read(path)
    File.read(File.join(ROOT, path), encoding: "UTF-8")
  end

  def test_shared_form_controls_are_borderless_but_keep_focus
    source = %w[components/_forms.scss components/_overlays.scss components/_fields.scss]
             .map { |path| read("__shared/app/assets/stylesheets/#{path}") }.join("\n")
    assert_includes source, "border: 0;"
    assert_includes source, "outline: var(--focus-ring);"
    # The rejected-field state moved to the layer that owns the field surface:
    # a danger border-colour and a tint declared in the component are cancelled
    # by that layer, so the state is an inset ring where the surface is set.
    assert_includes read("__shared/app/assets/stylesheets/_surface_chrome_minimal.scss"),
                    "box-shadow: inset 0 0 0 2px var(--danger);"
  end

  def test_auth_and_promo_surfaces_do_not_reintroduce_container_borders
    auth = read("__shared/app/assets/stylesheets/_auth_form.scss")
    promo = stylesheet_module("brgen", "vertical_promo")
    assert_includes auth, ".oauth_button {"
    assert_includes auth, "border: 0;"
    assert_includes stylesheet_module_names("brgen"), "vertical_promo"
    assert_includes promo, ".brgen_vertical_promo {"
    assert_includes promo, "background: var(--bg);"
    assert_includes promo, ".promo_disc {"
    assert_includes promo, "border: 0;"
  end

  def test_vertical_promo_action_does_not_duplicate_link_affordance_with_an_arrow
    source = read("brgen/app/views/home/_vertical_promo_unit.html.erb")
    assert_includes source, '<%= t("promo.#{slug}.action") %>'
    refute_includes source, "→"
  end

  def test_brgen_uses_the_shared_canonical_reduced_motion_reset
    source = stylesheet_source("brgen")
    stack = read("__shared/app/assets/stylesheets/_stack_brgen.scss")
    animations = read("__shared/app/assets/stylesheets/_animations.scss")

    assert_includes source, '@include meta.load-css("stack_brgen");'
    assert_includes stack, '@forward "animations";'
    assert_match(/@media \(prefers-reduced-motion: reduce\)[\s\S]*\*::before,[\s\S]*animation: none !important;[\s\S]*transition: none !important;[\s\S]*scroll-behavior: auto !important;/m, animations)
    canonical = /@media \(prefers-reduced-motion: reduce\)[^{]*\{\s*\*,\s*\*::before,\s*\*::after\s*\{[^}]*animation: none !important;/
    refute_match(canonical, source,
                 "brgen must not restate the shared canonical reset; it loads unlayered through stack_brgen")
    refute_includes source, "Last in the cascade: reduced motion must survive"
  end

  def test_consent_banner_is_mobile_first_and_preserves_equal_actions
    source = read("__shared/app/assets/stylesheets/_cookie_banner.scss")
    mobile, wide = source.split("@media (min-width: 960px)", 2)

    refute_match(/@media\s*\(\s*max-width\b/, source)
    assert_match(/\.cookie_banner\s*\{[^}]*grid-template-columns:\s*minmax\(0, 1fr\);[^}]*max-height:\s*min\(90dvh,\s*42rem\);[^}]*overflow-y:\s*auto;/m, mobile)
    assert_match(/\.cookie_banner_actions\s*\{[^}]*grid-template-columns:\s*repeat\(3, minmax\(0, 1fr\)\);/m, mobile)
    assert_match(/\.cookie_consent_preferences_actions\s*\{[^}]*grid-template-columns:\s*repeat\(auto-fit,\s*minmax\(min\(100%,\s*9rem\),\s*1fr\)\);/m, mobile)
    assert_match(/\.cookie_banner_button\s*\{[^}]*min-inline-size:\s*0;[^}]*min-height:\s*var\(--tap-min\);/m, mobile)
    assert_match(/\.cookie_consent_preferences\s*\{[^}]*grid-template-columns:\s*minmax\(0, 1fr\);/m, mobile)
    assert_match(/\.cookie_banner\s*\{[^}]*grid-template-columns:\s*minmax\(0, 1fr\) minmax\(0, 30rem\);/m, wide)
    assert_match(/\.cookie_consent_preferences\s*\{[^}]*grid-template-columns:\s*repeat\(2, minmax\(0, 1fr\)\);/m, wide)
    refute_match(/max-height:\s*none|overflow-y:\s*visible/, wide)
    assert_includes mobile, "overflow-wrap: anywhere;"
  end

  def test_mobile_sheets_scroll_in_short_viewports
    sources = [read("__shared/app/assets/stylesheets/_modal.scss"),
               stylesheet_module("brgen", "brgen_composer")]
    sources.each do |source|
      assert_match(/\.mobile_sheet\s*\{[^}]*min-height: min\(220px, 72dvh\);[^}]*max-height: 72dvh;[^}]*overflow-y: auto;/m, source)
      assert_match(/\.mobile_sheet_links a\s*\{[^}]*min-block-size: var\(--tap-min\);/m, source)
    end
  end

  def test_offline_links_are_quiet_but_recognizable_and_reachable
    source = read("__shared/app/assets/stylesheets/_offline_page.scss")
    assert_match(/\.offline_page_item a\s*\{[^}]*min-block-size: var\(--tap-min\);[^}]*text-decoration: underline;/m, source)
    assert_includes source, "overflow-wrap: anywhere;"
  end

  def test_long_identifiers_and_missing_photographs_do_not_distort_product_grids
    typography = read("__shared/app/assets/stylesheets/_typography.scss")
    ports = read("bsdports/app/assets/stylesheets/application.scss")
    wardrobe = read("amber/app/assets/stylesheets/application.scss")
    assert_match(/\.port_row\s*\{[^}]*grid-template-columns: minmax\(0, 1fr\);[^}]*overflow-wrap: anywhere;/m, ports)
    assert_match(/\.port_row > p code\s*\{[^}]*overflow-wrap: anywhere;[^}]*font-variant-numeric: tabular-nums;/m, ports)
    assert_match(/\.item_photo__placeholder\s*\{[^}]*background: var\(--surface-elevated\);[^}]*border: 0;/m, wardrobe)
    assert_match(/\.outfit_composition\s*\{[^}]*repeat\(2, minmax\(0, 1fr\)\)/m, wardrobe)
    assert_match(/\.outfit_composition img\s*\{[^}]*object-fit: contain;/m, wardrobe)
    assert_includes typography, "overflow-wrap: anywhere;"
  end

  def test_dialog_sheet_consent_and_affiliate_chrome_is_flat
    modal = read("__shared/app/assets/stylesheets/_modal.scss")
    cookie = read("__shared/app/assets/stylesheets/_cookie_banner.scss")
    affiliate = read("__shared/app/assets/stylesheets/_affiliate_feed_unit.scss")
    commerce = stylesheet_module("brgen", "brgen_core_shell")
    offline = read("__shared/app/assets/stylesheets/_offline_page.scss")
    widgets = read("__shared/app/assets/stylesheets/_shell_widgets.scss")

    [modal, cookie, affiliate, commerce, offline, widgets].each do |source|
      refute_match(/box-shadow:(?!\s*none\b)/, source)
    end

    assert_includes modal, ".dialog {"
    assert_includes cookie, ".cookie_banner {"
    assert_includes affiliate, ".affiliate_feed_unit {"
    assert_includes commerce, ".store_buybox {"
    assert_includes offline, ".offline_page_retry {"
    assert_includes widgets, ".sidebar_card {"
  end
end
