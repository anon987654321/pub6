# frozen_string_literal: true

require "test_helper"

# The player wrote a comment through a reflex whose socket never knew the
# reader, so every comment was dropped without a word.
class Playlist::TimestampedCommentsControllerTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    @user = User.strict_loading(false).create!(
      email_address: "tsc_#{SecureRandom.hex(3)}@brgen.no", password: "password123",
      username: "tsc_#{SecureRandom.hex(3)}", guest: false, city: @city
    )
    @track = Playlist::Track.create!(title: "Regnvær", artist: "", user: @user, source_type: "direct",
                                     source_url: "https://example.com/regn.mp3", privacy: "public")
    host! "brgen.no"
    post "/session", params: { email_address: @user.email_address, password: "password123" }
    host! "playlist.brgen.no"
  end

  def comment(track, **attributes)
    post "/timestamped_comments", params: { track_id: track.id, body: "Hei", timestamp: 1 }.merge(attributes), as: :json
  end

  test "a comment is kept at its moment and handed back for the player's list" do
    assert_difference -> { @track.timestamped_comments.count }, 1 do
      comment(@track, body: " Fin bro ", timestamp: 42.5)
    end

    assert_response :created
    assert_equal({ "time" => 42.5, "text" => "Fin bro" }, response.parsed_body)
    assert_equal @user.id, @track.timestamped_comments.last.user_id
  end

  test "an empty comment is refused with the reason" do
    assert_no_difference(-> { Playlist::TimestampedComment.count }) { comment(@track, body: "  ") }

    assert_response :unprocessable_entity
    assert_predicate response.parsed_body["errors"], :any?
  end

  test "a private track of someone else takes no comment" do
    other = Playlist::Track.create!(title: "Skjult", artist: "", user: nil, source_type: "direct",
                                    source_url: "https://example.com/skjult.mp3", privacy: "private")

    assert_no_difference(-> { Playlist::TimestampedComment.count }) { comment(other) }
    assert_response :not_found
  end
end
