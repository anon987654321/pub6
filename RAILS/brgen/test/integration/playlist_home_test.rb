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
    assert_select ".playlist-tunnel--autostart[data-playlist-tunnel-auto-start-value=true] canvas#playlist-canvas"
    assert_select ".playlist_overlay[hidden]"
    assert_select "button[data-action='click->playlist-tunnel#stop'][aria-label]"
  end

  # The home opened on J Dilla (operator, 2026-12-08). The rights rule that
  # followed (c3cc5ca1, 2026-12-12) supersedes it: the operator's own station
  # admits only the configured owner's published originals, before the
  # SoundCloud placeholder — a curated YouTube reference is third-party
  # content, and a display name alone is not proof of authorship.
  test "the station queue admits only the operator's originals before SoundCloud" do
    get "/"

    queue = JSON.parse(css_select(".playlist_tunnel").first["data-playlist-tunnel-tracks-value"])
    soundcloud = "https://soundcloud.com/test-account-887027088"
    assert_equal [ soundcloud ], queue.select { |t| t["soundcloud_url"].present? }.map { |t| t["soundcloud_url"] }
    assert queue.index { |t| t["soundcloud_url"] == soundcloud } == queue.size - 1,
           "the SoundCloud placeholder closes the queue"
  end

  test "the library is still one address away" do
    get "/playlists"

    assert_response :success
  end
end
