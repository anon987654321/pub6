# frozen_string_literal: true

require "minitest/autorun"
require_relative "support/stylesheet_modules"

class ChromeAuditFlatContractTest < Minitest::Test
  include StylesheetModules
  ROOT = File.expand_path("..", __dir__)
  SHARED_SHEETS = "__shared/app/assets/stylesheets"
  FORM_CONTROL_SHEETS = %w[components/_forms.scss components/_overlays.scss components/_fields.scss].freeze
  WIDE_BREAKPOINT = "@media (min-width: 768px)"

  def read(path)
    File.read(File.join(ROOT, path), encoding: "UTF-8")
  end

  def read_shared(name)
    read("#{SHARED_SHEETS}/#{name}")
  end

  def test_shared_form_controls_are_borderless_but_keep_focus
    source = FORM_CONTROL_SHEETS.map { |path| read_shared(path) }.join("\n")
    assert_includes source, "border: 0;"
    assert_includes source, "outline: var(--focus-ring);"
    assert_includes source, "outline: 2px solid var(--danger);"
    assert_includes source, "color-mix(in srgb, var(--danger) 8%, var(--surface))"
  end

  def test_auth_and_promo_surfaces_do_not_reintroduce_container_borders
    auth = read_shared("_auth_form.scss")
    promo = stylesheet_module("brgen", "vertical_promo")
    assert_includes auth, ".oauth-button {"
    assert_includes auth, "border: 0;"
    assert_includes stylesheet_module_names("brgen"), "vertical_promo"
    assert_includes promo, ".brgen-vertical-promo {"
    assert_includes promo, "background: var(--bg);"
    assert_includes promo, ".promo-disc {"
    assert_includes promo, "border: 0;"
  end

  def test_vertical_promo_action_does_not_duplicate_link_affordance_with_an_arrow
    source = read("brgen/app/views/home/_vertical_promo_unit.html.erb")
    assert_includes source, '<%= t("promo.#{slug}.action") %>'
    refute_includes source, "→"
  end

  def test_brgen_uses_the_shared_canonical_reduced_motion_reset
    source = stylesheet_source("brgen")
    stack = read_shared("_stack_brgen.scss")
    animations = read_shared("_animations.scss")

    assert_includes source, '@include meta.load-css("stack_brgen");'
    assert_includes stack, '@forward "animations";'
    assert_match(/@media \(prefers-reduced-motion: reduce\)[\s\S]*\*::before,[\s\S]*animation: none !important;[\s\S]*transition: none !important;[\s\S]*scroll-behavior: auto !important;/m, animations)
    canonical = /@media \(prefers-reduced-motion: reduce\)[^{]*\{\s*\*,\s*\*::before,\s*\*::after\s*\{[^}]*animation: none !important;/
    refute_match(canonical, source,
                 "brgen must not restate the shared canonical reset; it loads unlayered through stack_brgen")
    refute_includes source, "Last in the cascade: reduced motion must survive"
  end

  # The banner is authored for the phone first: one column, a capped scroll
  # height, and actions that share the width instead of a stretched third choice
  # that outweighed reject.
  def test_consent_banner_is_mobile_first
    source = read_shared("_cookie_banner.scss")
    mobile = source.split(WIDE_BREAKPOINT, 2).first

    refute_match(/@media\s*\(\s*max-width\b/, source,
                 "the shared consent banner must not use a max-width override")
    assert_match(/\.cookie-banner\s*\{[^}]*grid-template-columns:\s*1fr;[^}]*max-height:\s*min\(90dvh,\s*42rem\);[^}]*overflow-y:\s*auto;/m, mobile)
    # The actions row is a grid of equal columns now: on a phone the third
    # choice wraps into a cell as wide as the other two instead of a full row
    # that outweighed reject. Equal width is the mobile-first intent the old
    # flex + justify-content: stretch pairing approximated.
    assert_match(/\.cookie-banner-actions\s*\{[^}]*grid-template-columns:\s*repeat\(auto-fit,\s*minmax\(min\(100%,\s*9rem\),\s*1fr\)\);/m, mobile)
    assert_match(/\.cookie-banner-button\s*\{[^}]*flex:\s*1 1 9rem;/m, mobile)
    assert_match(/\.cookie-consent-preferences\s*\{[^}]*grid-template-columns:\s*1fr;/m, mobile)
  end

  def test_consent_banner_restores_the_wide_layout_above_the_breakpoint
    wide = read_shared("_cookie_banner.scss").split(WIDE_BREAKPOINT, 2).last

    assert_match(/\.cookie-banner\s*\{[^}]*grid-template-columns:\s*minmax\(0, 1fr\) auto;[^}]*max-height:\s*none;[^}]*overflow-y:\s*visible;/m, wide)
    assert_match(/\.cookie-banner-button\s*\{[^}]*flex:\s*0 1 auto;/m, wide)
    assert_match(/\.cookie-consent-preferences\s*\{[^}]*grid-template-columns:\s*minmax\(0, 1fr\) minmax\(18rem, 1fr\);/m, wide)
  end

  FLAT_SURFACES = {
    "_modal.scss" => ".dialog {",
    "_cookie_banner.scss" => ".cookie-banner {",
    "_affiliate_feed_unit.scss" => ".affiliate_feed_unit {",
    "_offline_page.scss" => ".offline-page-retry {",
    "_shell_widgets.scss" => ".sidebar-card {",
  }.freeze

  def test_dialog_sheet_consent_and_affiliate_chrome_is_flat
    FLAT_SURFACES.each do |name, selector|
      source = read_shared(name)
      refute_match(/box-shadow:(?!\s*none\b)/, source, "#{name} reintroduced a shadow")
      assert_includes source, selector
    end

    commerce = stylesheet_module("brgen", "brgen_core_shell")
    refute_match(/box-shadow:(?!\s*none\b)/, commerce, "brgen_core_shell reintroduced a shadow")
    assert_includes commerce, ".store-buybox {"
  end
end
