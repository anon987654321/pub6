# frozen_string_literal: true

require "application_system_test_case"

# The operator's mockup for dating's first screen: on a phone the splash is the
# whole screen, and "dating" is set larger than "sveip for å begynne". Live, a
# 140px tab strip and 20px gutters framed it, and on a wide screen vw-sized type
# set the prompt larger than the word.
class DatingSplashLayoutTest < ApplicationSystemTestCase
  include CityHostSystemTest

  setup do
    Brgen::CitySeed.sync! if City.table_exists? && !City.exists?(domain: "brgen.no")
  end

  teardown { current_window.resize_to(1400, 1000) }

  MEASURE = <<~JS
    (() => {
      const box = s => document.querySelector(s).getBoundingClientRect()
      const size = s => parseFloat(getComputedStyle(document.querySelector(s)).fontSize)
      const shown = s => [...document.querySelectorAll(s)].some(e => e.getClientRects().length > 0)
      const splash = box(".dating_splash")
      return { viewport: innerWidth, content: document.querySelector(".app_shell").clientWidth, left: splash.left, top: splash.top, width: splash.width, prompt: size(".dating_splash_start"),
               title: size(".dating_splash_title"), nav: shown(".nav_swiper"), chat: shown(".nearby_chat_widget"),
               brand: shown(".brand_mark"), touch: getComputedStyle(document.querySelector(".dating_splash")).touchAction }
    })()
  JS

  def measure_at(width, height)
    current_window.resize_to(width, height)
    visit_city("dating", "/")
    assert_selector ".dating_splash"
    evaluate_script(MEASURE)
  end

  test "on a phone the splash is the whole screen, with the brand mark as the way home" do
    m = measure_at(390, 844)

    assert_equal [ 0, 0 ], [ m["left"], m["top"] ].map(&:round), "the splash is inset"
    # Headless Chrome keeps a window at least 500px wide; still a phone layout.
    assert_operator m["viewport"], :<, 768
    # The yardstick is .app_shell's content width: the shell is the scroll
    # container (overflow-y: auto, scrollbar-width: thin), so its internal
    # scrollbar takes part of innerWidth, and a gutter is what it takes from.
    assert_in_delta m["content"], m["width"], 1, "the splash leaves gutters"
    refute m["nav"], "the tab strip frames the splash"
    refute m["chat"], "the chat pill covers the splash"
    assert m["brand"], "the brand mark is the way home"
    assert_equal "pan-y pinch-zoom", m["touch"], "the splash blocks zoom"
  end

  test "on a wide screen the splash runs the full width under the nav" do
    m = measure_at(1280, 800)

    assert_equal 0, m["left"].round, "the splash sits in a feed column"
    # Edge to edge means the shell's content width: .app_shell scrolls the
    # page and its thin scrollbar is part of the window, not a gutter.
    assert_in_delta m["content"], m["width"], 1
    assert m["nav"], "the wide nav stays beside the mark"
  end

  test "the word is larger than the prompt at every width" do
    [ [ 390, 844 ], [ 1280, 800 ] ].each do |width, height|
      m = measure_at(width, height)

      assert_operator m["title"], :>, m["prompt"] * 1.6, "#{width}: prompt #{m["prompt"]}, title #{m["title"]}"
    end
  end
end
