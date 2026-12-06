# frozen_string_literal: true

require "test_helper"

# Who may open or play-count a recording: a private playlist is members-only
# rather than absent, and a private, expired or held recording stays its
# owner's alone.
class PlaylistVisibilityTest < ActionDispatch::IntegrationTest
  TEST_PASSWORD = ENV.fetch("BRGEN_TEST_PASSWORD") { SecureRandom.hex(16) }

  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.current_tenant = @city
    @owner = member("pv_own")
    @stranger = member("pv_str")
    @playlist = Playlist::Playlist.create!(name: "Privat #{SecureRandom.hex(3)}", user: @owner, public_access: false)
  end

  teardown { ActsAsTenant.current_tenant = nil }

  def member(handle)
    User.strict_loading(false).create!(
      email_address: "#{handle}@brgen.no", password: TEST_PASSWORD, username: handle, guest: false, city: @city
    )
  end

  def sign_in_as(user)
    host! "brgen.no"
    post session_path, params: { email_address: user.email_address, password: TEST_PASSWORD }
    host! "radio.brgen.no"
  end

  def track_for(user, title: "Regnvær", privacy: "public")
    Playlist::Track.create!(title:, artist: "Bergen", user:, source_type: "direct",
                            source_url: "https://example.com/#{SecureRandom.hex(3)}.mp3", privacy:)
  end

  test "a private playlist is members-only, not a 404" do
    sign_in_as(@stranger)

    get playlist.playlist_path(@playlist)
    assert_response :forbidden
    assert_select "h2.empty-state-title"
  end

  test "the owner still sees a private playlist" do
    sign_in_as(@owner)

    get playlist.playlist_path(@playlist)
    assert_response :success
    assert_includes response.body, @playlist.name
  end

  test "a set page counts its likes in the reader's language" do
    set = Playlist::Set.create!(name: "Sett #{SecureRandom.hex(3)}", user: @owner)
    host! "radio.brgen.no"

    get playlist.set_path(set)
    assert_response :success
    assert_includes response.body, I18n.t("playlist.likes", count: 0, locale: :nb)
    assert_not_includes response.body, "0 likes"
  end

  test "the recording library filters title and genre and keeps private recordings owner-only" do
    public_track = track_for(@owner, title: "Synth marker")
    public_track.update!(genre: "Techno")
    hidden = track_for(@owner, title: "Hidden marker", privacy: "private")
    track_for(@stranger, title: "Other marker").update!(genre: "Jazz")
    sign_in_as(@stranger)

    get playlist.hosted_tracks_path, params: { q: "marker", genre: "techno" }
    assert_response :success
    assert_select ".radio-track-card", count: 1
    assert_includes response.body, public_track.title
    assert_not_includes response.body, hidden.title

    get playlist.hosted_tracks_path, params: { mine: "1" }
    assert_not_includes response.body, hidden.title
    assert_not_includes response.body, public_track.title

    sign_in_as(@owner)
    get playlist.hosted_tracks_path, params: { mine: "1" }
    assert_includes response.body, hidden.title
    assert_select ".radio-track-card-share", count: 1
  end

  test "deleted creators' public recordings cannot be opened or counted" do
    track = track_for(@owner)
    @owner.update_columns(deletion_scheduled_at: 7.days.from_now)
    sign_in_as(@stranger)

    get playlist.hosted_track_path(track)
    assert_response :not_found
    assert_no_difference -> { Playlist::Listen.count } do
      post playlist.listens_path, params: { track_id: track.id }
    end
    assert_response :not_found
  end

  test "hosted audio rechecks privacy on every new playback request" do
    track = Playlist::Track.new(title: "Original", user: @owner, privacy: "public")
    track.audio_file.attach(io: StringIO.new("ID3fake"), filename: "original.mp3", content_type: "audio/mpeg")
    track.save!
    sign_in_as(@stranger)

    get playlist.hosted_track_path(track)
    assert_response :success
    assert_select "[data-playlist-player-src-value=?]", playlist.audio_hosted_track_path(track)
    assert_not_includes response.body, "/rails/active_storage/blobs/redirect/"
    get playlist.audio_hosted_track_path(track)
    assert_response :redirect
    assert_includes response.headers["Cache-Control"], "no-store"

    track.update!(privacy: "private")
    get playlist.audio_hosted_track_path(track)
    assert_response :not_found
    sign_in_as(@owner)
    get playlist.audio_hosted_track_path(track)
    assert_response :redirect

    track.update!(expires_at: 1.minute.ago)
    get playlist.audio_hosted_track_path(track)
    assert_response :not_found
  end

  test "a private track cannot be play-counted by id" do
    hidden = track_for(@owner, privacy: "private")
    sign_in_as(@stranger)

    assert_no_difference -> { Playlist::Listen.count } do
      post playlist.listens_path, params: { track_id: hidden.id }
    end
    assert_response :not_found
  end

  test "expired and held tracks cannot be opened or counted by other listeners" do
    expired = track_for(@owner, title: "Expired recording")
    held = track_for(@owner, title: "Held recording", privacy: "unlisted")
    expired.update_columns(expires_at: 1.minute.ago)
    held.update_columns(review_held_at: Time.current)
    sign_in_as(@stranger)

    [ expired, held ].each do |track|
      get playlist.hosted_track_path(track)
      assert_response :not_found
      assert_no_difference -> { Playlist::Listen.count } do
        post playlist.listens_path, params: { track_id: track.id }
      end
      assert_response :not_found
    end
  end

  test "public collections do not publish private tracks" do
    hidden = track_for(@owner, title: "Private recording marker", privacy: "private")
    public_track = track_for(@owner, title: "Public recording marker")
    list = Playlist::Playlist.create!(name: "Privacy list", user: @owner, public_access: true)
    set = Playlist::Set.create!(name: "Privacy set", user: @owner, privacy: "public")
    [ list, set ].each do |collection|
      [ hidden, public_track ].each { |track| collection.add_track!(track, user: @owner) }
    end
    sign_in_as(@stranger)

    [ playlist.playlist_path(list), playlist.set_path(set) ].each do |path|
      get path
      assert_response :success
      assert_includes response.body, public_track.title
      assert_not_includes response.body, hidden.title
    end
  end
end
