# frozen_string_literal: true

require "test_helper"

# A play count ranks tracks. One address gets a bounded number of counted
# listens in five minutes, whatever guest sessions it opens.
class Playlist::ListensControllerTest < ActionDispatch::IntegrationTest
  setup do
    Rails.cache.clear
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    @user = User.strict_loading(false).create!(
      email_address: "listen_#{SecureRandom.hex(3)}@brgen.no", password: "password123",
      username: "listen_#{SecureRandom.hex(3)}", guest: false, city: @city
    )
    @track = Playlist::Track.create!(title: "Regnvær", artist: "", user: @user, source_type: "direct",
                                     source_url: "https://example.com/regn.mp3", privacy: "public")
    host! "brgen.no"
    post "/session", params: { email_address: @user.email_address, password: "password123" }
    host! "playlist.brgen.no"
  end

  teardown { Rails.cache.clear }

  test "an address past the ceiling is told to slow down, then allowed again" do
    120.times { post "/listens", params: { track_id: @track.id }, as: :json }
    post "/listens", params: { track_id: @track.id }, as: :json
    assert_response :too_many_requests

    travel 5.minutes + 1.second do
      post "/listens", params: { track_id: @track.id }, as: :json
      assert_response :success
    end
  end
end
