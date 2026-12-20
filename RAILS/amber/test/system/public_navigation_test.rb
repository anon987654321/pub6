# frozen_string_literal: true

require "application_system_test_case"

class PublicNavigationTest < ApplicationSystemTestCase
  test "guest home exposes its primary actions and responsive navigation" do
    visit root_path

    # Through the keys, and in whichever language amber negotiated for this
    # browser — headless Chrome sends Accept-Language: en, the suite's own
    # default is nb, and pinning either one made this test fail for a reason
    # that has nothing to do with navigation.
    locale = find("html", visible: :all)[:lang]
    # The heading is for screen readers; the page shows the mark and the looks.
    assert_equal I18n.t("home.looks.title", locale: locale), find("h1", visible: :all).text(:all).strip
    assert_selector ".amber_corner a[aria-label='#{I18n.t("nav.sign_in", locale: locale)}']"
    # The skip link is off-screen until focused, and Selenium reports "" for a
    # hidden node's text — so read textContent explicitly rather than filtering
    # on a string the driver can never see.
    skip_link = find("a.skip_link[href='#main-content']", visible: :all)
    assert_equal I18n.t("skip_to_content", locale: locale), skip_link.text(:all).strip
    assert_selector "main#main-content"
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
  end
end
