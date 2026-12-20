# frozen_string_literal: true

require "application_system_test_case"

class PublicNavigationTest < ApplicationSystemTestCase
  test "home remains usable with Turbo and responsive navigation" do
    visit root_path

    # Through the keys, not the English copy: brgen.no renders in nb, so these
    # became "Hopp til hovedinnhold" and "Hovednavigasjon" when the chrome was
    # localised. What the test is checking is that the skip link and the primary
    # nav are present and labelled, which is locale-independent.
    # visible: :all because the skip link is supposed to be invisible here. It is
    # clipped to 1x1 with clip-path/opacity:0 until :focus (_shell.scss), which is
    # the standard pattern, and Selenium reports "" for the visible text of
    # clipped content -- so the plain `text:` filter asserted something the design
    # guarantees can never be true. Matching on all text still proves what this
    # test is for: the link is present, points at #main-content, and is labelled.
    assert_selector "a.skip_link[href='#main-content']",
                    text: I18n.t("skip_to_content"), visible: :all
    assert_selector "main#main-content"
    # The switcher is the nav at every width now (_brgen_navigation), so the
    # labelled primary nav is one press away rather than standing in the header.
    find(".nav_switch").click
    assert_selector "nav[aria-label='#{I18n.t("nav.primary_nav")}']"
    send_keys :escape
    assert_no_selector "meta[name='turbo-cache-control'][content='no-cache']", visible: :all

    page.current_window.resize_to(390, 844)
    assert_selector "nav.dot_nav[data-ready] button[data-dot-trigger]", visible: true
    assert_selector "nav.dot_nav [data-dot-links][hidden]", visible: :all
    # The consent notice and the welcome dialog overlay the bottom chrome until
    # answered, so a guest reaches the trigger the way a person does: by
    # answering both first.
    find("#cookie-consent-banner button[data-action='cookie-consent#reject']").click
    find(".welcome_onboarding .welcome_onboarding_secondary").click
    find("nav.dot_nav button[data-dot-trigger]").click
    assert_selector "nav.dot_nav[data-open] a[aria-current='page']", visible: true
    find("nav.dot_nav[data-open] a[aria-current='page']").send_keys(:escape)
    assert_selector "nav.dot_nav button[data-dot-trigger]", visible: true
    MasterScreenshotEvidence.capture(page)
  end

  # The page scrolls inside .app_shell, and a listener that never heard that left
  # the bar standing over the text for months.
  test "the main navigation leaves while reading down and returns on the way up" do
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia",
                                    features: [ { name: "prefers-reduced-motion", value: "no-preference" } ])
    visit root_path
    execute_script("document.querySelector('main').style.minHeight = '300vh'")
    execute_script("document.querySelector('.app_shell').scrollTo(0, 500)")
    assert_selector ".nav_swiper.nav_swiper_hidden", visible: :all
    execute_script("document.querySelector('.app_shell').scrollTo(0, 300)")
    assert_no_selector ".nav_swiper.nav_swiper_hidden", visible: :all
  ensure
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [])
  end

  test "home page has no axe-core accessibility violations" do
    visit root_path
    assert_accessible
  end
end
