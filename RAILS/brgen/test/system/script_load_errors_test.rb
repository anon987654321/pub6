# frozen_string_literal: true

require "application_system_test_case"

# The playlist tunnel module asked
# playlist_brgen_visual for an export it does not have.
class ScriptLoadErrorsTest < ApplicationSystemTestCase
  include CityHostSystemTest

  setup do
    Brgen::CitySeed.sync! if City.table_exists? && !City.exists?(domain: "brgen.no")
  end

  test "the playlist tunnel module loads" do
    visit_city(nil, "/")
    loaded = page.evaluate_async_script(<<~JS)
      const done = arguments[arguments.length - 1]
      import("playlist_brgen_tunnel")
        .then((tunnel) => done(typeof tunnel.PlaylistBrgen === "function" && tunnel.MODES.length > 0 ? "loaded" : "partial"))
        .catch((error) => done(String(error)))
    JS

    assert_equal "loaded", loaded
  end
end
