# frozen_string_literal: true

require "application_system_test_case"

# Behaviour of the shared engine's chrome, measured in Chrome: the theme
# toggle's two states, the button's motion and hover, the bundled faces, the
# consent cookie's reach across a city's hosts and the draft autosave's pause in
# a hidden tab. The page-side probes are in shared_chrome_probes.js.
class SharedChromeBehaviourTest < ApplicationSystemTestCase
  include CityHostSystemTest

  PROBES = File.read(File.expand_path("shared_chrome_probes.js", __dir__))

  setup do
    Brgen::CitySeed.sync! if City.table_exists? && !City.exists?(domain: "brgen.no")
  end

  def probe(call)
    execute_script(PROBES) unless evaluate_script("Boolean(window.sharedChromeProbes)")
    evaluate_script("window.sharedChromeProbes.#{call}")
  end

  def theme = evaluate_script("document.documentElement.dataset.theme || null")
  def stored_theme = evaluate_script(%(localStorage.getItem("brgen-theme")))
  def label(state) = I18n.t("theme.#{state}", locale: :nb)
  def patches = evaluate_script("window.autosavePatches")
  def browser = page.driver.browser

  # brgen writes its own theme (dark), so the device has no vote and the toggle
  # swaps light and dark. Removing the server's theme on connect painted every
  # new visitor light and then black.
  test "the theme toggle keeps the server's dark and swaps light and dark" do
    visit_city(nil, "/")
    toggle = find("button.theme_toggle")
    assert_equal "dark", theme
    assert_nil stored_theme
    assert_equal label(:dark), toggle["aria-label"]

    toggle.click
    assert_equal "light", theme
    assert_equal "light", stored_theme
    assert_equal label(:light), toggle["aria-label"]

    toggle.click
    assert_equal "dark", theme
    assert_equal "dark", stored_theme
    assert_equal label(:dark), toggle["aria-label"]
  end

  test "a pressed button settles without overshoot and only a hovering pointer dims it" do
    visit_city(nil, "/")

    refute_includes probe("buttonTiming()"), "1.56", "the M3 spring's overshoot is still on .button"
    assert_equal "(hover: hover)", probe("hoverCondition()")
  end

  test "the page declares one bundled mono and no unread faces" do
    visit_city(nil, "/")
    families = probe("fontFamilies()").uniq

    assert_includes families, "JetBrainsMono Nerd Font"
    [ "Source Serif 4", "Source Sans 3", "Source Code Pro" ].each do |family|
      refute_includes families, family, "#{family} is declared on a brgen page"
    end
  end

  test "a cookie choice made on brgen.no holds on its subdomains" do
    visit_city(nil, "/")
    decline_optional_cookies
    assert wait_until { evaluate_script("document.cookie").include?("pub4_consent=") }

    visit_city("markedsplass", "/")
    assert_no_selector "#cookie-consent-banner"
    visit_city("dating", "/")
    assert_no_selector "#cookie-consent-banner"
  end

  test "a hidden tab saves its draft once and then stops the interval" do
    user = User.strict_loading(false).create!(
      email_address: "autosave_#{SecureRandom.hex(3)}@brgen.no", password: "password123",
      username: "autosave#{SecureRandom.hex(3)}", guest: false
    )
    sign_in_on_city(user)
    visit_city(nil, "/posts/new")
    assert_selector "form[data-controller~='autosave']"
    probe("watchAutosave()")

    probe("typeDraft()")
    probe("hideTab(true)")
    assert wait_until(1.5) { patches == 1 }, "hiding the tab did not save the draft at once"

    # Let that save answer first: an answer that lands after the next edit marks
    # the draft clean again.
    sleep 1
    probe("typeDraft()")
    sleep 6
    assert_equal 1, patches, "the interval kept saving in a hidden tab"

    probe("hideTab(false)")
    assert wait_until(7) { patches == 2 }, "the interval did not resume when the tab came back"
  end

  # brgen centres its page header, and from 640px the shared header turned into
  # a row ending flush right: the title stayed centred while TV's "Strøm" and
  # "Kanaler" sat on the right edge, and centred again on a phone.
  test "a desktop page header centres its actions under the title" do
    visit_city("tv", "/channels")

    centre = lambda do |selector|
      evaluate_script("(r => r.left + r.width / 2)(document.querySelector(arguments[0]).getBoundingClientRect())",
                      selector)
    end
    title = centre.call(".page_header h1")
    actions = centre.call(".page_header > nav")
    assert_in_delta title, actions, 2, "the actions share the title's centre"
  end

  # The nav is a popover sheet at every width (_brgen_navigation: "the desktop
  # row and the switcher-hiding are gone; the popover sheet is the nav
  # everywhere"), and the shared [popover] cap (24rem) once cut that sheet to
  # 432px at "Marke" instead of the viewport's width.
  test "the switcher opens a full-width sheet at every width" do
    width_of = -> { evaluate_script("document.getElementById('nav_sections').getBoundingClientRect().width") }

    [ [ 1280, 800 ], [ 390, 844 ] ].each do |width, height|
      current_window.resize_to(width, height)
      visit_city(nil, "/")
      switch = find(".nav_switch", text: I18n.t("nav.vertical.front", locale: :nb))
      assert_no_selector "#nav_sections .nav_link", visible: true
      switch.click
      assert_selector "#nav_sections .nav_link", count: 8, visible: true
      assert_in_delta evaluate_script("innerWidth"), width_of.call, 1, "the sheet spans the viewport at #{width}px"
      send_keys :escape
      assert_no_selector "#nav_sections .nav_link", visible: true
      assert_equal "nav_switch", evaluate_script("document.activeElement.className"),
                   "Escape returns focus to the switcher at #{width}px"
    end
  ensure
    current_window.resize_to(1400, 1000)
  end

  # The nav counter pill once rode the bar's top edge at y=0 and could be cut
  # by the bar's own overflow: it keeps a rhythm step from the top and stays
  # inside the bar, on a desktop and on a phone. The bar is the switcher's
  # sheet at every width, so the reader opens it first.
  test "the nav counter pill keeps clear of the top and inside its bar" do
    [ [ 1400, 1000 ], [ 390, 844 ] ].each do |width, height|
      current_window.resize_to(width, height)
      visit_city("maps", "/places")
      find(".nav_switch").click
      box = probe("badgeBox()")

      assert_operator box["top"], :>=, 8, "clear of the viewport top at #{width}px"
      assert_operator box["top"], :>=, box["barTop"], "inside the bar at #{width}px"
      assert_operator box["bottom"], :<=, box["barBottom"], "inside the bar at #{width}px"
    end
  ensure
    current_window.resize_to(1400, 1000)
  end

  # On a phone the third consent choice took a full row of its own, wider than
  # reject, and the nearby-chat pill (same z-index, later in the DOM) sat over
  # the banner. The three choices share one width and nothing covers them.
  test "the consent choices are equal and uncovered on a phone" do
    browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                        width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
    visit_city("maps", "/places")
    buttons = probe("consentButtons()")

    assert_equal 3, buttons.size
    assert_equal 1, buttons.uniq { _1["width"] }.size, "equal widths: #{buttons.inspect}"
    assert buttons.all? { _1["reachable"] }, "a choice is covered: #{buttons.inspect}"
  ensure
    browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end
end
