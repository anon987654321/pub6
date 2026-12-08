# frozen_string_literal: true

require "test_helper"

# playlist.brgen.no opens on the warp tunnel, playing J Dilla first
# (operator, 2026-12-08); the library moved to /playlists.
class PlaylistHomeTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    ActsAsTenant.current_tenant = City.find_by!(domain: "brgen.no")
    host! "playlist.brgen.no"
  end

  teardown { ActsAsTenant.current_tenant = nil }

  test "the home is the tunnel, set to start on arrival, with a stop control" do
    get "/"

    assert_response :success
    assert_select ".radio-tunnel--autostart[data-radio-tunnel-auto-start-value=true] canvas#radio-canvas"
    assert_select ".radio-overlay[hidden]"
    assert_select "button[data-action='click->radio-tunnel#stop'][aria-label]"
  end

  test "J Dilla opens the queue" do
    get "/"

    queue = JSON.parse(css_select(".radio-tunnel").first["data-radio-tunnel-tracks-value"])
    dilla = Brgen::RadioBergenManifest.youtube_tracks.count { |t| t[:artist] == "J Dilla" }

    assert_operator dilla, :>=, 4
    assert_equal [ "J Dilla" ] * dilla, queue.first(dilla).map { |t| t["artist"] }
  end

  test "the library is still one address away" do
    get "/playlists"

    assert_response :success
  end
end
