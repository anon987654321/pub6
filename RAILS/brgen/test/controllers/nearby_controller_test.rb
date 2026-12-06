# frozen_string_literal: true

require "test_helper"

class NearbyControllerTest < ActionDispatch::IntegrationTest
  FIXTURE_PASSWORD = "password12345"

  setup do
    host! "brgen.no"
  end

  test "room without a stored location redirects with an alert" do
    user = located_user("nolocation", nil, nil)
    sign_in(user)

    get nearby_room_path
    assert_redirected_to nearby_path
    assert_equal I18n.t("flash.location_required_for_nearby"), flash[:alert]
  end

  test "room creates and joins an anonymous geo-scoped group room" do
    lat, lng = random_base_coords
    user = located_user("room", lat, lng)
    sign_in(user)

    assert_difference -> { Conversation.count }, 1 do
      get nearby_room_path
    end

    conversation = Conversation.find_by!(slug: geo_room_slug(lat, lng))
    assert conversation.channel?
    assert_nil conversation.city_id
    assert conversation.participants.include?(user)
    assert_redirected_to channel_path(conversation.slug)
  end

  test "two users within the radius land in the same shared room" do
    # Same coordinates for both -- proves the grouping (same cell -> same
    # slug -> same room), without risking a random base that happens to sit
    # near a cell boundary and pushes a small offset into the next cell over.
    lat, lng = random_base_coords
    a = located_user("a", lat, lng)
    b = located_user("b", lat, lng)

    sign_in(a)
    get nearby_room_path

    sign_in(b)
    get nearby_room_path

    room = Conversation.find_by!(slug: geo_room_slug(lat, lng))
    assert_equal [ a.id, b.id ].sort, ConversationParticipant.where(conversation_id: room.id).pluck(:user_id).sort
  end

  test "messages in a geo room render under the anonymous handle, not the real display name" do
    lat, lng = random_base_coords
    user = located_user("anon", lat, lng, username: "realname")
    sign_in(user)
    get nearby_room_path
    conversation = Conversation.find_by!(slug: geo_room_slug(lat, lng))

    post conversation_messages_url(conversation), params: { message: { content: "hello nearby" } }
    get channel_path(conversation.slug)

    assert_includes response.body, user.anon_handle
    refute_includes response.body, "realname"
  end

  test "a deletion-pending user cannot be targeted for a nearby chat" do
    lat, lng = random_base_coords
    me = located_user("me", lat, lng)
    leaving = located_user("leaving", lat, lng)
    leaving.update_columns(deleted_at: Time.current, deletion_scheduled_at: 7.days.from_now)

    sign_in(me)

    post nearby_path, params: { user_id: leaving.id }

    assert_response :not_found
    assert_nil Conversation.direct_between(me, leaving)
  end

  test "a chat with someone nearby opens as a message request for them" do
    lat, lng = random_base_coords
    me = located_user("asker", lat, lng, city: bergen)
    other = located_user("asked", lat, lng, city: bergen)
    sign_in(me)

    post nearby_path, params: { user_id: other.id }

    conversation = Conversation.direct_between(me, other)
    assert conversation, "no conversation was opened"
    assert conversation.conversation_participants.find_by(user: other).request?, "the stranger got an accepted DM"
  end

  test "someone who blocked you is neither listed nor reachable nearby" do
    lat, lng = random_base_coords
    me = located_user("blocked", lat, lng, city: bergen)
    other = located_user("blocker", lat, lng, city: bergen)
    other.block!(me)
    sign_in(me)

    get nearby_path
    # The list shows anon handles, never display names; the chat button's
    # user_id is what would reach them.
    assert_select "form input[name=user_id][value=?]", other.id.to_s, count: 0

    post nearby_path, params: { user_id: other.id }
    assert_redirected_to nearby_path
    assert_nil Conversation.direct_between(me, other)
  end

  test "the list holds people in range who shared a location lately, and nobody else" do
    lat, lng = random_base_coords
    me = located_user("lister", lat, lng)
    near = located_user("near", lat + 0.01, lng)
    far = located_user("far", lat + 1.0, lng)
    stale = located_user("stale", lat, lng)

    User.where(id: [ me.id, near.id, far.id ]).update_all(location_updated_at: 1.hour.ago)
    stale.update_columns(location_updated_at: 2.days.ago)
    sign_in(me)

    get nearby_path

    listed = css_select("form input[name=user_id]").map { |input| Integer(input["value"]) }
    assert_equal [ near.id ], listed, "only the fresh, in-range person, and never the viewer"
  end

  # A distance to 0.1 km, read from three places, pins a stranger down; the list
  # says only which band someone is in, and its order says no more than that.
  test "the list shows a distance band, never a precise distance" do
    lat, lng = random_base_coords
    me = located_user("bander", lat, lng)
    # About 0.4 km and about 3 km north of the viewer.
    close = located_user("close", lat + 0.0035, lng)
    middle = located_user("middle", lat + 0.027, lng)
    User.where(id: [ me.id, close.id, middle.id ]).update_all(location_updated_at: 1.hour.ago)
    sign_in(me)

    get nearby_path(radius_km: 10)

    assert_includes response.body, I18n.t("nearby.distance_band.under_1")
    assert_includes response.body, I18n.t("nearby.distance_band.2_to_5")
    assert_no_match(/\d+[.,]\d km/, response.body)
    assert_equal "under_1", NearbyController.distance_band(0.4)
    assert_equal "1_to_2", NearbyController.distance_band(1.0)
    assert_equal "2_to_5", NearbyController.distance_band(4.99)
    assert_equal "over_5", NearbyController.distance_band(5.0)
  end

  test "visiting an unknown geo-room slug directly does not auto-create it" do
    get channel_path("nearby-999:999")
    assert_redirected_to channels_path
    refute Conversation.exists?(slug: "nearby-999:999")
  end

  private

  def sign_in(user)
    post session_path, params: { email_address: user.email_address, password: FIXTURE_PASSWORD }
  end

  # Controller tests here are not transactionally isolated from each other, so
  # every test picks its own base coordinate and no two geo slugs collide.
  def random_base_coords
    [ 40 + rand(40.0), -20 + rand(60.0) ]
  end

  def geo_room_slug(lat, lng)
    "nearby-#{Shared::GeoLocatable.cell_id(lat: lat, lng: lng, km: Conversation::GEO_ROOM_RADIUS_KM)}"
  end

  # brgen.no scopes users to Bergen; a user with no city is a 404 to the endpoint.
  def bergen
    Brgen::CitySeed.sync! if City.table_exists?
    City.find_by!(domain: "brgen.no")
  end

  def located_user(tag, lat, lng, city: nil, username: nil)
    attributes = {
      email_address: "nearby-#{tag}-#{SecureRandom.hex(4)}@example.com",
      password: FIXTURE_PASSWORD,
      latitude: lat,
      longitude: lng
    }
    attributes[:city] = city if city
    attributes[:username] = username if username
    User.create!(**attributes)
  end
end
