# frozen_string_literal: true

require "application_system_test_case"

# Every vertical's front page, signed out and empty, as a first visitor meets
# it. Live on 2026-12-17 Messenger's heading was cut through its descenders,
# Dating said nobody was nearby 980px down the page, and Playlist opened
# SoundCloud for a visitor who had just declined optional cookies.
class FrontPagesHoldUpTest < ApplicationSystemTestCase
  include CityHostSystemTest

  PAGES = {
    "front" => [ nil, "/" ], "marketplace" => [ "markedsplass", "/" ], "deals" => [ "markedsplass", "/deals" ],
    "takeaway" => [ "takeaway", "/" ], "dating" => [ "dating", "/?start=1" ], "playlist" => [ "playlist", "/" ],
    # radio is the legacy accept-alias; its visit is what keeps proving the
    # alias still resolves and renders (the 2026-12-19 rename sed had folded
    # this entry into playlist's, silently dropping the alias host).
    "radio" => [ "radio", "/" ], "tv" => [ "tv", "/" ], "messenger" => [ "messenger", "/" ],
    "places" => [ "maps", "/places" ]
  }.freeze
  SIZES = { "phone" => [ 390, 844 ], "desktop" => [ 1280, 800 ] }.freeze

  MEASURE = <<~JS
    (() => {
      const shown = e => e.getClientRects().length > 0 && !e.closest(".visually_hidden") && e.getBoundingClientRect().width > 1
      const cut = e => {
        const style = getComputedStyle(e)
        return style.overflowY !== "visible" && parseFloat(style.lineHeight) < parseFloat(style.fontSize) * 1.15
      }
      const empty = [...document.querySelectorAll("main .empty_state")].find(shown)
      return {
        cut: [...document.querySelectorAll("main h1, main h2, main h3")].filter(e => shown(e) && cut(e)).map(e => e.textContent.trim()),
        empty: empty ? Math.round(empty.getBoundingClientRect().top + scrollY) : null,
        wide: document.documentElement.scrollWidth - innerWidth,
        height: innerHeight,
        outside: [...performance.getEntriesByType("resource").map(e => e.name), ...[...document.querySelectorAll("iframe")].map(e => e.src)]
          .filter(Boolean).map(u => new URL(u, location).hostname).filter(h => h && !/(^|\\.)brgen\\.no$/.test(h))
      }
    })()
  JS

  setup do
    Brgen::CitySeed.sync! if City.table_exists? && !City.exists?(domain: "brgen.no")
    city = City.find_by!(domain: "brgen.no")
    { "Fløibanen" => "attraction", "KODE Lysverket" => "museum", "Nygårdsparken" => "park" }.each do |name, kind|
      Place.create!(city:, name:, kind:, latitude: 60.39, longitude: 5.32, source: "openstreetmap", external_id: "node/#{name.hash}")
    end
  end

  teardown { current_window.resize_to(1400, 1000) }

  SIZES.each do |size, dimensions|
    test "no front page cuts a heading, hides its empty message or calls outside on a #{size}" do
      faults = PAGES.flat_map do |name, (subdomain, path)|
        current_window.resize_to(*dimensions)
        visit_city(subdomain, path)
        decline_optional_cookies if has_css?("#cookie-consent-banner", visible: true, wait: 1)
        find("button.welcome_onboarding_close").click if has_css?("button.welcome_onboarding_close", visible: true, wait: 1)
        sleep 1
        faults_on(name, evaluate_script(MEASURE)).tap { save_capture(name, size) }
      end

      assert_empty faults, faults.join("\n")
    end
  end

  test "the welcome card keeps its buttons on a short laptop screen" do
    current_window.resize_to(1280, 800)
    visit_city(nil, "/")
    decline_optional_cookies if has_css?("#cookie-consent-banner", visible: true, wait: 2)
    page.save_screenshot(File.join(ENV["FRONT_PAGE_CAPTURES"], "welcome.png")) if ENV["FRONT_PAGE_CAPTURES"]

    room = evaluate_script(<<~JS)
      document.querySelector(".welcome_onboarding_card").getBoundingClientRect().bottom -
        document.querySelector(".welcome_onboarding_primary").getBoundingClientRect().bottom
    JS
    assert_operator room, :>=, 8, "the primary button is cut by the card"
  end

  test "the empty marketplace action starts above consent on a phone" do
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                    width: 390, height: 844, deviceScaleFactor: 1, mobile: true)
    visit_city("markedsplass", "/")
    assert_selector ".bol_catalog_layout__bare .empty_state_action"
    assert_selector "#cookie-consent-banner", visible: true

    position = evaluate_script(<<~JS)
      (() => {
        const action = document.querySelector(".bol_catalog_layout__bare .empty_state_action");
        const banner = document.querySelector("#cookie-consent-banner");
        return { actionBottom: action.getBoundingClientRect().bottom,
                 bannerTop: banner.getBoundingClientRect().top };
      })()
    JS
    assert_operator position.fetch("actionBottom"), :<=, position.fetch("bannerTop"),
                    "the consent sheet covers the empty marketplace action"
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    current_window.resize_to(1400, 1000)
  end

  test "playlist names the outside player and opens it only on play" do
    visit_city("playlist", "/")
    decline_optional_cookies if has_css?("#cookie-consent-banner", visible: true, wait: 2)

    # The queue holds only the outside player, so play means the studio machine
    # (dilla). Nothing outside is fetched before a press: the outside track is
    # still named, with its own address, and no player iframe has a source.
    assert_selector ".playlist_source_credit", text: "SoundCloud"
    assert_no_selector ".playlist_youtube_container iframe[src]", visible: :all
    find(".playlist_tunnel button[data-action*='playlist-tunnel#play']").click
    assert_selector ".playlist_studio iframe[src]", visible: :all
    assert_no_selector ".playlist_youtube_container iframe[src]", visible: :all
  end

  private

  def faults_on(name, seen)
    [
      ("#{name}: cut headings #{seen["cut"].inspect}" if seen["cut"].any?),
      ("#{name}: empty message #{seen["empty"]}px down a #{seen["height"]}px screen" if seen["empty"].to_i > seen["height"]),
      ("#{name}: #{seen["wide"]}px wider than the screen" if seen["wide"].positive?),
      ("#{name}: called #{seen["outside"].uniq.join(", ")}" if seen["outside"].any?),
    ].compact
  end

  def save_capture(name, size)
    page.save_screenshot(File.join(ENV["FRONT_PAGE_CAPTURES"], "#{name}_#{size}.png")) if ENV["FRONT_PAGE_CAPTURES"]
  end
end
