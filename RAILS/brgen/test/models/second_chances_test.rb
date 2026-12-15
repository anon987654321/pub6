# frozen_string_literal: true

require "test_helper"

# Things that were final and should not be, and links that led nowhere.
class SecondChancesTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.current_tenant = @city
    host! "brgen.no"
    @owner = person("eier")
    @guest = person("gjest")
  end

  teardown { ActsAsTenant.current_tenant = nil }

  def person(tag)
    User.strict_loading(false).create!(email_address: "#{tag}-#{SecureRandom.hex(4)}@brgen.no", password: "password123",
                                       city: @city, email_verified_at: Time.current)
  end

  def open_as_guest(**attributes)
    post session_path, params: { email_address: @guest.email_address, password: "password123" }
    notice = Notification.create!(user: @guest, title: "Se her", kind: "alert", **attributes)
    get notice.push_path
    response.location
  end

  test "a hashtag keeps its Norwegian letters and a link's fragment is none" do
    post = Post.create!(user: @owner, city: @city, title: "Sol #Bergensvær",
                        content: '<p>Se <a href="https://a.no/side#topp">her</a>, det&#39;s #Ørret</p>')
    assert_equal %w[bergensvær ørret], post.hashtags.pluck(:name).sort

    get hashtag_path("bergensvær")
    assert_response :success
  end

  test "someone whose ban ran out can be banned again" do
    community = Community.create!(name: "Fjell", city: @city, user: @owner)
    CommunityBan.create!(community:, user: @guest, banned_by: @owner, expires_at: 1.day.ago)

    assert CommunityBan.new(community:, user: @guest, banned_by: @owner).save
    assert_equal 1, CommunityBan.where(community:, user: @guest).count
  end

  test "a report resolved in error and then dismissed brings the post back" do
    post = Post.create!(user: @owner, city: @city, title: "Uskyldig", content: "Hei")
    report = ModerationWorkflow.report!(reporter: @guest, target: post, reason: "spam")
    ModerationWorkflow.transition!(report:, status: "resolved")
    assert post.reload.removed_at

    ModerationWorkflow.transition!(report: ModerationReport.find(report.id), status: "dismissed")
    assert_nil post.reload.removed_at
    assert_not TrustSignal.exists?(source: "moderation_report:#{report.id}")
  end

  test "an event moved to another place is on the map there" do
    first, second = [ [ "Kafe A", 60.39 ], [ "Kafe B", 60.45 ] ].map do |name, latitude|
      Place.create!(city: @city, name:, kind: "cafe", latitude:, longitude: 5.32)
    end
    event = Event.create!(user: @owner, city: @city, title: "Quiz", starts_at: 2.days.from_now, place: first, venue_name: "")
    assert_equal "Kafe A", event.venue_name

    event.update!(place_id: second.id)
    assert_equal [ "Kafe B", 60.45 ], [ event.venue_name, event.latitude.to_f ]

    event.update!(place_id: first.id, venue_name: "Bakrommet")
    assert_equal "Bakrommet", event.venue_name
  end

  test "a notification opens the page it is about" do
    thread = Post.create!(user: @owner, city: @city, title: "Tråd", content: "Hei")
    comment = Comment.create!(user: @owner, commentable: thread, content: "Svar")
    assert_match %r{/posts/#{thread.id}#comment_#{comment.id}\z}, open_as_guest(notifiable: comment)
    assert_match %r{//m[a-z]+\.brgen\.no/saved_searches}, open_as_guest(source_type: "Marketplace::SavedSearch",
                                                                        source_id: saved_search.id)
  end

  test "a follower is not told which anonymous posts a person wrote" do
    @guest.follow!(@owner)
    named = Post.create!(user: @owner, city: @city, title: "Med navn", content: "Hei")
    hidden = Post.create!(user: @owner, city: @city, title: "Uten navn", content: "Hei", anonymous: true)

    assert_includes @guest.timeline_posts, named
    assert_not_includes @guest.timeline_posts, hidden
    assert_includes @owner.timeline_posts, hidden
  end

  test "the activity list tells what a person published, not what they did in private" do
    open_list = Playlist::Playlist.create!(user: @owner, city: @city, name: "Delt liste", public_access: true)
    secret_list = Playlist::Playlist.create!(user: @owner, city: @city, name: "Hemmelig liste")
    club = Community.create!(name: "Lukket", city: @city, user: @owner, privacy: "private")
    inside = Post.create!(user: @owner, city: @city, community: club, title: "Inne", content: "Hei")
    Comment.create!(user: @owner, commentable: inside, content: "Svar")
    thread = Conversation.find_or_create_direct(@owner, @guest)
    Message.create!(conversation: thread, sender: @owner, content: "Hei", message_type: "text")
    assert ActivityEvent.exists?(event_name: "MessageSent", actor_id: @owner.id), "guard: the message is recorded"

    shown = ActivityEvent.visible.public_only.readable_by(@guest).where(actor_id: @owner.id)
    assert_equal [ [ "Playlist::Playlist", open_list.id ] ], shown.pluck(:subject_type, :subject_id)
    assert_not_equal open_list.id, secret_list.id

    get activity_events_path
    assert_response :success
    assert_includes response.body, "Delt liste"
    assert_not_includes response.body, "Hemmelig liste"
  end

  test "erasing an account takes its search, listening and whereabouts with it" do
    place = Place.create!(city: @city, name: "Kafe", kind: "cafe", latitude: 60.39, longitude: 5.32)
    SearchRecent.record!(@owner, "advokat skilsmisse")
    PlaceCheckIn.create!(user: @owner, place:, checked_in_at: Time.current)
    Dating::Match.create!(initiator: @owner, receiver: @guest, status: "pending")
    Encounter.create!(user: @owner)
    @owner.update_columns(deleted_at: Time.current, deletion_scheduled_at: 1.day.ago)

    UserPurgeJob.perform_now

    assert @owner.reload.email_address.start_with?("purged-")
    assert_not SearchRecent.exists?(user_id: @owner.id)
    assert_not PlaceCheckIn.exists?(user_id: @owner.id)
    assert_not Dating::Match.exists?(initiator_id: @owner.id)
    assert_not Encounter.exists?(user_id: @owner.id)
  end

  test "an account deleted on its own server is no longer sent to" do
    actor = FediActor.create!(uri: "https://a.example/gone", inbox_url: "https://a.example/inbox", last_fetched_at: Time.current)
    FediFollow.create!(user: @owner, fedi_actor: actor, direction: "inbound", state: "accepted")
    delete = { "id" => "#{actor.uri}#delete", "type" => "Delete", "actor" => actor.uri, "object" => actor.uri }

    assert_equal :deleted, Fediverse::InboxProcessor.new(delete, actor).call
    assert_empty @owner.followers_inboxes
  end

  def saved_search = Marketplace::SavedSearch.create!(user: @guest, city: @city, query: "sofa")

  test "posts go to followers, not to the accounts a person follows" do
    actor = FediActor.create!(uri: "https://a.example/u", inbox_url: "https://a.example/inbox", last_fetched_at: Time.current)
    FediFollow.create!(user: @owner, fedi_actor: actor, direction: "outbound", state: "accepted")
    assert_empty @owner.followers_inboxes
  end
end
