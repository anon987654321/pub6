# frozen_string_literal: true

require "test_helper"

# Playlist and TV pages that looked finished and did not do what they offered.
class PlaylistKeepsItsWordTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.current_tenant = @city
    @owner = member("rk_owner")
    @editor = member("rk_editor")
    @viewer = member("rk_viewer")
    @list = Playlist::Playlist.create!(name: "Kveld #{SecureRandom.hex(3)}", user: @owner, public_access: true)
    @set = Playlist::Set.create!(name: "Sett #{SecureRandom.hex(3)}", user: @owner, privacy: "private")
    [ @list, @set ].each do |target|
      target.collaborations.create!(user: @editor, role: "editor")
      target.collaborations.create!(user: @viewer, role: "viewer")
    end
    host! "playlist.brgen.no"
  end

  teardown { ActsAsTenant.current_tenant = nil }

  def member(handle)
    User.strict_loading(false).create!(
      email_address: "#{handle}@brgen.no", password: "password123", username: handle, guest: false, city: @city
    )
  end

  def sign_in_as(user, host: "playlist.brgen.no")
    host! "brgen.no"
    post session_path, params: { email_address: user.email_address, password: "password123" }
    host! host
  end

  def track(title)
    Playlist::Track.create!(title:, artist: "Bergen", user: @owner, source_type: "direct",
                            source_url: "https://example.com/#{title}.mp3", privacy: "public")
  end

  test "the page another site frames has the player's stylesheet and scripts" do
    get playlist.embed_playlist_path(@list)

    assert_select "link[rel=stylesheet]"
    assert_select "script[type=importmap]"
    assert_select "[data-controller=playlist-player]"
    assert_select "nav.tab_bar", count: 0
  end

  test "a dragged track lands where it was dropped and nothing shares its place" do
    entries = %w[en to tre].map { |title| @list.add_track!(track(title), user: @owner) }
    sign_in_as(@owner)

    patch playlist.playlist_track_path(@list, entries.last), params: { position: 1 }

    rows = Playlist::PlaylistTrack.where(playlist_playlist_id: @list.id).includes(:track)
    assert_equal %w[tre en to], rows.map { |row| row.track.title }
    assert_equal [ 1, 2, 3 ], rows.map(&:position)
  end

  test "taking a track out takes it off the count" do
    entry = @list.add_track!(track("en"), user: @owner)
    @list.add_track!(track("to"), user: @owner)
    sign_in_as(@owner)
    delete playlist.playlist_track_path(@list, entry)

    assert_equal 1, Playlist::Playlist.where(id: @list.id).pick(:tracks_count)
  end

  test "a track without a title is refused in words" do
    sign_in_as(@owner)
    post playlist.playlist_tracks_path(@list), params: { playlist_track: { title: "", source_url: "" } }

    assert_redirected_to playlist.playlist_path(@list)
    assert flash[:alert].present?
  end

  test "an editor cannot delete what somebody else owns" do
    sign_in_as(@editor)
    delete playlist.playlist_path(@list)
    delete playlist.set_path(@set)

    assert Playlist::Playlist.exists?(@list.id)
    assert Playlist::Set.exists?(@set.id)
    get playlist.playlist_path(@list)
    assert_select "form[action=?] input[name=_method][value=delete]", playlist.playlist_path(@list), count: 0
  end

  test "a viewer can leave, and cannot take somebody else off" do
    mine = @set.collaborations.find_by!(user: @viewer)
    other = @set.collaborations.find_by!(user: @editor)
    sign_in_as(@viewer)

    delete playlist.set_collaboration_path(@set, other)
    assert Playlist::Collaboration.exists?(other.id)
    delete playlist.set_collaboration_path(@set, mine)
    assert_redirected_to playlist.sets_path
    refute Playlist::Collaboration.exists?(mine.id)
  end

  test "the set page's sketch form saves a sketch" do
    sign_in_as(@owner)
    get playlist.set_path(@set)
    assert_select "form[action=?] input[name='dilla_sketch[name]']", playlist.set_dilla_sketches_path(@set)

    assert_difference -> { Playlist::DillaSketch.count } do
      post playlist.set_dilla_sketches_path(@set), params: { dilla_sketch: { name: "Regn", state: "{\"pat_\":{\"swing\":54}}" } }
    end
    assert_equal({ "pat_" => { "swing" => 54 } }, Playlist::DillaSketch.order(:id).last.state)
  end

  test "a sketch on the lab's defaults is saved too" do
    sign_in_as(@owner)
    assert_difference -> { Playlist::DillaSketch.count } do
      post playlist.set_dilla_sketches_path(@set), params: { dilla_sketch: { name: "Regn" } }
    end
  end

  test "a rendered sketch joins its set as a track" do
    sketch = Playlist::DillaSketch.create!(set: @set, user: @owner, name: "Regn", state: { pat_: {} })
    sketch.render.attach(io: StringIO.new("ID3"), filename: "regn.mp3", content_type: "audio/mpeg")

    made = Playlist::DillaSketch.strict_loading(false).find(sketch.id).publish_as_track!

    assert_equal [ made.id ], Playlist::SetTrack.where(playlist_set_id: @set.id).pluck(:playlist_track_id)
    assert_equal @owner.display_name, made.artist
  end

  test "a YouTube short plays" do
    short = Playlist::Track.new(source_type: "youtube", source_url: "https://www.youtube.com/shorts/abcdefghijk")
    assert_equal "https://www.youtube.com/embed/abcdefghijk", short.external_embed_url
  end
end
