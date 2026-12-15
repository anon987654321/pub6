# frozen_string_literal: true

require "test_helper"

# What one person may not reach through a side door: a private community's post
# by crossposting it, its name on a public post, a stranger's inbox through a
# story, and another account's notifications on a shared browser.
class ReaderBoundariesTest < ActionDispatch::IntegrationTest
  include ActionCable::TestHelper

  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.current_tenant = @city
    @insider = create_user("rb_insider")
    @outsider = create_user("rb_outsider")
    @private = create_community("Lukket", privacy: "private")
    @private.community_memberships.create!(user: @insider, role: "owner")
    @open = create_community("Torg")
  end

  teardown { ActsAsTenant.current_tenant = nil }

  def create_user(name)
    User.strict_loading(false).create!(email_address: "#{name}@brgen.no", password: "password123",
                                       username: name, guest: false)
  end

  def create_community(name, **attributes)
    Community.create!(name: "#{name} #{SecureRandom.hex(3)}", user: @insider, **attributes)
  end

  def create_post(community:, **attributes)
    Post.create!(user: @insider, community:, title: "Internt #{SecureRandom.hex(3)}", **attributes)
  end

  def sign_in_as(user)
    host! "brgen.no"
    post session_path, params: { email_address: user.email_address, password: "password123" }
  end

  test "a post the reader may not open cannot be crossposted out of its community" do
    secret = create_post(community: @private)
    sign_in_as(@outsider)

    assert_no_difference -> { Post.count } do
      post post_crossposts_path(secret), params: { community_id: @open.slug }
    end
    assert_response :not_found
  end

  test "a public post does not name the private community it was also sent to" do
    original = create_post(community: @open)
    original.build_crosspost(community: @private, user: @insider).save!

    sign_in_as(@outsider)
    get post_path(original)
    assert_response :success
    assert_not_includes response.body, @private.name

    sign_in_as(@insider)
    get post_path(original)
    assert_includes response.body, @private.name
  end

  test "bookmarks leave out a post whose community the reader has left" do
    secret = create_post(community: @private)
    @private.community_memberships.create!(user: @outsider, role: "member")
    @outsider.bookmark!(secret)
    sign_in_as(@outsider)
    get saved_path
    assert_includes response.body, secret.title

    @private.community_memberships.find_by!(user_id: @outsider.id).destroy!
    get saved_path
    assert_not_includes response.body, secret.title
  end

  test "a stranger's answer to a story waits as a message request" do
    story = Story.new(user: @insider, caption: "Sol")
    attach_pixel!(story.media, filename: "story.png")
    story.save!
    sign_in_as(@outsider)
    post story_replies_path(story), params: { content: "Hei" }

    thread = Conversation.direct_between(@outsider, @insider)
    assert_predicate thread.conversation_participants.find_by!(user_id: @insider.id), :request?
  end

  test "a browser's push endpoint belongs to whoever signed in last" do
    subscription = { endpoint: "https://push.example/abc", keys: { p256dh: "k", auth: "a" } }
    [ @insider, @outsider ].each do |user|
      sign_in_as(user)
      post push_subscriptions_path, params: subscription, as: :json
      assert_response :created
    end
    assert_equal [ @outsider.id ], PushSubscription.where(endpoint: subscription[:endpoint]).pluck(:user_id)
  end

  test "an arrival is announced to people here now, and to neither side of a block" do
    here = create_user("rb_here")
    gone = create_user("rb_gone")
    blocked = create_user("rb_blocked")
    [ here, gone, blocked ].each { _1.update_columns(latitude: 60.39, longitude: 5.32, location_updated_at: Time.current) }
    gone.update_columns(location_updated_at: 2.weeks.ago)
    blocked.block!(@outsider)
    sign_in_as(@outsider)
    [ here, gone, blocked ].each { clear_messages("nearby_alerts_#{_1.id}") }
    patch location_path, params: { latitude: 60.39, longitude: 5.32 }, headers: { "ACCEPT" => "application/json" }

    assert_response :success
    heard = [ here, gone, blocked ].select { broadcasts("nearby_alerts_#{_1.id}").any? }
    assert_equal [ here ], heard
  end

  test "an owner stays the owner when appointed as moderator" do
    sign_in_as(@insider)
    post community_moderators_path(@private), params: { user_id: @insider.id }
    assert_redirected_to community_moderators_path(@private)
    assert_equal "owner", @private.community_memberships.find_by!(user_id: @insider.id).role
  end

  test "someone whose ban ran out can be banned again" do
    CommunityBan.create!(community: @private, user: @outsider, banned_by: @insider, expires_at: 1.minute.from_now)
    travel 2.minutes do
      assert CommunityBan.create!(community: @private, user: @outsider, banned_by: @insider).persisted?
    end
  end

  test "an address that never confirmed is sent the mail again" do
    host! "brgen.no"
    signup = { email_subscription: { email: "lost-mail@example.test", agreed_to_marketing: "1" } }
    assert_emails(2) { 2.times { post email_subscriptions_path, params: signup } }
  end
end
