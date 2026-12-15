# frozen_string_literal: true

require "test_helper"
require "shared/foreign_key_examples"

# SQLite enforces the schema's foreign keys, so deleting a record whose model
# does not declare who points at it is a 500 on a delete button rather than an
# error a form can show. Each of these was one.
class ForeignKeyDependencyTest < ActiveSupport::TestCase
  KNOWN_GAPS = [
    # Framework-owned: Blob#purge removes these itself.
    "ActiveStorage::Blob <- active_storage_attachments.blob_id",
    "ActiveStorage::Blob <- active_storage_variant_records.blob_id",
    # Cities, neighbourhoods and places are seeded and never deleted from the
    # app. Taking a whole city's content with one is not a default to have.
    "City <- communities.city_id",
    "City <- dating_location_pings.city_id",
    "City <- dating_path_crossings.city_id",
    "City <- dating_profiles.city_id",
    "City <- events.city_id",
    "City <- marketplace_listings.city_id",
    "City <- marketplace_saved_searches.city_id",
    "City <- marketplace_stores.city_id",
    "City <- partner_programs.city_id",
    "City <- playlist_playlists.city_id",
    "City <- share_drafts.city_id",
    "City <- stories.city_id",
    "City <- takeaway_restaurants.city_id",
    "City <- tv_channels.city_id",
    "Neighborhood <- dating_location_pings.neighborhood_id",
    "Neighborhood <- dating_path_crossings.neighborhood_id",
    "Neighborhood <- events.neighborhood_id",
    "Neighborhood <- posts.neighborhood_id",
    "Place <- events.place_id",
    # Reaction fills reactable in from post, so Shared::Reactable's cascade has them.
    "Post <- reactions.post_id",
    # MenuItemsController keeps a dish that has been ordered, as unavailable.
    "Takeaway::MenuItem <- takeaway_order_items.menu_item_id",
    # Records that outlive the account. An erased account keeps its row with the
    # personal data removed (UserPurgeJob), and a guest named here is kept.
    "User <- audit_events.actor_id",
    "User <- business_verifications.requested_by_id",
    "User <- commerce_ledger_entries.actor_id",
    "User <- commerce_ledger_entries.user_id",
    "User <- community_bans.banned_by_id",
    "User <- partner_memberships.user_id",
    "User <- s2s_attributions.user_id",
    "User <- s2s_conversions.user_id",
  ].freeze

  include Shared::ForeignKeyExamples

  setup do
    Brgen::CitySeed.sync! unless City.exists?(domain: "brgen.no")
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.current_tenant = @city
    @user = create_user("fk")
    @other = create_user("fk-other")
  end

  teardown { ActsAsTenant.current_tenant = nil }

  def create_user(prefix, **attributes)
    User.strict_loading(false).create!(email_address: "#{prefix}-#{SecureRandom.hex(4)}@brgen.no",
                                       password: "password123", city: @city, **attributes)
  end

  # Found by id, as every controller does, so a cascade that strict-loads fails.
  def destroy_found(record) = record.class.find(record.id).destroy!

  test "a post somebody bookmarked can be deleted" do
    post = Post.create!(user: @user, title: "Bokmerket", content: "…")
    Bookmark.create!(user: @other, post:)

    assert_difference("Bookmark.count", -1) { destroy_found(post) }
  end

  test "a track leaves the sets, parties and sketches that used it" do
    track = Playlist::Track.create!(user: @user, title: "Spor")
    set = Playlist::Set.create!(name: "Sett", user: @user, privacy: "public")
    Playlist::SetTrack.create!(set:, track:, user: @user)
    party = Playlist::ListeningParty.create!(set:, host: @user, current_track: track, status: "active",
                                             join_code: SecureRandom.hex(3))
    sketch = Playlist::DillaSketch.create!(user: @user, track:, name: "Skisse", state: "{}")

    assert_difference("Playlist::SetTrack.count", -1) { destroy_found(track) }
    assert_nil party.reload.current_track_id
    assert_nil sketch.reload.track_id
  end

  test "an episode outlives its video and a stream outlives its channel" do
    channel = Tv::Channel.create!(user: @user, name: "Kanal", slug: "kanal-#{SecureRandom.hex(3)}")
    show = Tv::Show.create!(channel:, title: "Serie", description: "…")
    video = Tv::Video.create!(user: @user, channel:, title: "Klipp", description: "…")
    episode = Tv::Episode.create!(show:, video:, title: "En", number: 1)
    stream = Tv::LiveStream.create!(user: @user, channel:, title: "Direkte", stream_key: SecureRandom.hex(8))

    destroy_found(video)

    assert_nil episode.reload.video_id

    destroy_found(channel)

    assert_nil stream.reload.channel_id
  end

  test "a shop with a partner programme says why it cannot be deleted" do
    store = Marketplace::Store.create!(owner: @user, name: "Butikk", slug: "butikk-#{SecureRandom.hex(3)}")
    Partner::Program.create!(store:, name: "Partner", commission_model: "cpa_percent", commission_rate: 500)
    found = Marketplace::Store.find(store.id)

    refute found.destroy
    assert_predicate found.errors[:base], :any?
  end

  test "a guest who followed a partner link and reacted to a post can be collected" do
    guest = create_user("fk-guest", guest: true)
    store = Marketplace::Store.create!(owner: @user, name: "Butikk", slug: "butikk-#{SecureRandom.hex(3)}")
    program = Partner::Program.create!(store:, name: "Partner", commission_model: "cpa_percent", commission_rate: 500)
    membership = Partner::Membership.create!(program:, user: @other)
    click = Partner::Click.create!(membership:, user: guest, visitor_digest: "d" * 64,
                                   occurred_at: Time.current, expires_at: 1.day.from_now)
    post = Post.create!(user: @user, title: "Likt", content: "…")
    post.reactions.create!(user: guest, kind: "like")

    assert_difference("Reaction.count", -1) { destroy_found(guest) }
    assert_nil click.reload.user_id, "the partner's click is still the partner's click"
  end
end
