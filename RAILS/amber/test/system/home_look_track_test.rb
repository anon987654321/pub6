# frozen_string_literal: true

require "application_system_test_case"

# A home look's track is a focusable scroll group. It steps one slide at a
# time from the arrow keys and from the previous/next buttons under it.
class HomeLookTrackTest < ApplicationSystemTestCase
  test "the mannequin holds its outfit unaided and keeps breathing after a manual choice" do
    # The figure honors the host reduce-motion setting. This test is about the
    # moving figure, so it asks for motion whatever the host prefers.
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [ { name: "prefers-reduced-motion", value: "no-preference" } ])
    visit root_path
    stage = ".amber_mannequin_carousel"
    assert_selector "#{stage} .swiper-slide-active:nth-child(1)"
    # Outfit selection is deliberate: nothing advances without a choice.
    sleep 3
    assert_selector "#{stage} .swiper-slide-active:nth-child(1)"
    execute_script("arguments[0].click()", find(".amber_mannequin_controls button:last-child"))
    assert_selector "#{stage} .swiper-slide-active:nth-child(2)"
    frame = "document.querySelector('.amber_mannequin canvas').toDataURL()"
    first = page.evaluate_script(frame)
    assert wait_until { page.evaluate_script(frame) != first }, "selecting clothes froze the figure"
    assert_selector "#{stage} .swiper-slide-active:nth-child(2)"
  end

  test "the first outfit starts above the cookie banner on the initial desktop viewport" do
    current_window.resize_to(1363, 936)
    visit root_path
    assert_selector ".amber_masthead__home .amber_logo_home"
    assert_selector ".amber_mannequin_outfit.swiper-slide-active img"
    assert_selector "#cookie-consent-banner", visible: true
    position = page.evaluate_script(<<~JS)
      (() => {
        const stage = document.querySelector(".amber_mannequin_stage");
        const banner = document.querySelector("#cookie-consent-banner");
        return { top: stage.getBoundingClientRect().top,
                 visibleBottom: Math.min(window.innerHeight, banner.getBoundingClientRect().top) };
      })()
    JS
    assert_operator position.fetch("top") + 96, :<=, position.fetch("visibleBottom"),
                    "the first screen should show the start of the outfit above consent"
  ensure
    current_window.resize_to(1400, 1000)
  end

  test "home looks give every outfit an editorial media frame" do
    visit root_path
    unfold_looks

    assert_selector ".amber_look_media", minimum: 4
  end

  # Next carried the whole stage out of view, and nobody saw it while the
  # garments had no pictures.
  test "the mannequin wears each outfit in turn where it stands" do
    visit root_path
    find("button.welcome_onboarding_close").click if has_css?("button.welcome_onboarding_close", visible: true, wait: 1)
    stage = find(".amber_mannequin_stage").native.rect

    worn = 4.times.map do
      outfit = find(".amber_mannequin_outfit.swiper-slide-active")
      assert_operator (outfit.native.rect.x - stage.x).abs, :<=, 2
      assert_operator outfit.all("img", visible: true).size, :>=, 4
      outfit["aria-label"].tap { execute_script("arguments[0].click()", find(".amber_mannequin_controls button:last-child")) && sleep(1) }
    end

    assert_equal 4, worn.uniq.size
  end

  test "the arrow keys and the previous and next buttons step a look one slide at a time" do
    visit root_path
    unfold_looks
    locale = page_locale
    track = find("#amber-look-track-0")
    stage = track.ancestor(".amber_look_stage")
    previous = stage.find_button(I18n.t("home.looks.previous", locale: locale), disabled: :all)
    following = stage.find_button(I18n.t("home.looks.next", locale: locale))

    assert previous.disabled?, "previous is disabled at the start of the track"

    press track, :arrow_right
    assert_track_at track, 1

    following.click
    assert_track_at track, 2
    refute previous.disabled?, "previous is enabled once the track has moved"

    previous.click
    assert_track_at track, 1

    press track, :arrow_left
    assert_track_at track, 0
    assert wait_until { previous.disabled? }, "previous is disabled back at the start"
  end

  test "vertical wheel gestures over the home carousels scroll the document both ways" do
    visit root_path
    find("button.welcome_onboarding_close").click if has_css?("button.welcome_onboarding_close", visible: true, wait: 1)
    unfold_looks

    [ ".amber_mannequin_carousel", "#amber-look-track-0" ].each do |selector|
      surface = find(selector)
      execute_script("arguments[0].scrollIntoView({ block: 'center', behavior: 'instant' })", surface)
      start = document_scroll
      wheel_over(surface, 0, 120)
      assert wait_until { document_scroll > start + 20 }, "#{selector} traps downward scrolling"
      down = document_scroll
      wheel_over(surface, 0, -120)
      assert wait_until { document_scroll < down - 20 }, "#{selector} traps upward scrolling"
    end

    track = find("#amber-look-track-0")
    execute_script("arguments[0].scrollIntoView({ block: 'center', behavior: 'instant' })", track)
    start = document_scroll
    wheel_over(track, track.native.rect.width, 0)
    assert_track_at track, 1
    assert_in_delta start, document_scroll, 2, "horizontal wheel scroll moves the page"
  end

  # At 1440 "Bymorgen" broke inside the word as Bym / orge / n. A look title
  # wraps only between words, in Norwegian and English, at each tile width.
  BROKEN_WORDS = "[...document.querySelectorAll('.amber_look_title')].flatMap((title) => {" \
                 " const node = title.firstChild; let start = 0;" \
                 " return title.textContent.split(' ').filter((word) => {" \
                 " const range = document.createRange(); range.setStart(node, start);" \
                 " range.setEnd(node, start + word.length); start += word.length + 1;" \
                 " return new Set([...range.getClientRects()].map((r) => Math.round(r.top))).size > 1 }) })"

  SPILLED = "[...document.querySelectorAll('.amber_look_title')].filter((title) => {" \
            " const range = document.createRange(); range.selectNodeContents(title);" \
            " const text = range.getBoundingClientRect();" \
            " const tile = title.closest('.amber_look').getBoundingClientRect();" \
            " return text.left < tile.left - 1 || text.right > tile.right + 1 }).map((title) => title.textContent)"

  test "a look title wraps only between words at every tile width" do
    [ 1024, 1280, 1440 ].each do |width|
      current_window.resize_to(width, 900)

      %w[nb en].each do |locale|
        open_home(locale)

        assert_empty evaluate_script(BROKEN_WORDS), "#{locale} at #{width}px"
        assert_empty evaluate_script(SPILLED), "#{locale} spills at #{width}px"
      end
    end
    browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                    width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
    open_home("nb")
    assert_empty evaluate_script(BROKEN_WORDS), "nb at 390px"
    assert_empty evaluate_script(SPILLED), "nb spills at 390px"
  ensure
    browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    current_window.resize_to(1400, 1000)
  end

  private

  def browser = page.driver.browser

  def document_scroll = evaluate_script("document.scrollingElement.scrollTop").to_f

  # Real Chromium wheel input exercises the browser default action, unlike
  # dispatching an untrusted JavaScript WheelEvent.
  def wheel_over(element, dx, dy)
    x, y = evaluate_script(<<~JS, element)
      ((rect) => [
        Math.round((Math.max(0, rect.left) + Math.min(innerWidth, rect.right)) / 2),
        Math.round((Math.max(0, rect.top) + Math.min(innerHeight, rect.bottom)) / 2)
      ])(arguments[0].getBoundingClientRect())
    JS
    browser.execute_cdp("Input.dispatchMouseEvent", type: "mouseWheel", x:, y:, deltaX: dx, deltaY: dy)
  end

  # The four looks wait in a fold under the mannequin.
  def unfold_looks
    assert_selector ".amber_mannequin_details"
    execute_script("document.querySelector('.amber_mannequin_details').open = true")
  end

  # Layout only: straight to the page, without turbo-rails' visit hook, which
  # waits for the cable stream and times out on a loaded machine.
  def open_home(locale)
    browser.navigate.to("#{Capybara.current_session.server.base_url}#{root_path(locale:)}")
    unfold_looks
    assert_selector ".amber_look_title", minimum: 4
  end

  def press(track, key)
    execute_script("arguments[0].focus()", track)
    page.send_keys(key)
  end

  # The track's scroll position is the start of slide `index`, measured from
  # the first slide as the controller measures it.
  def assert_track_at(track, index)
    distance = "arguments[0].children[arguments[1]].offsetLeft - arguments[0].firstElementChild.offsetLeft"
    gap = -> { evaluate_script("Math.abs(arguments[0].scrollLeft - (#{distance}))", track, index).to_f }
    assert wait_until { gap.call <= 1 }, "track is not at slide #{index}"
  end
end
