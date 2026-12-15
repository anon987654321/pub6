# frozen_string_literal: true

require "test_helper"

class CreatorAndProfileBoundariesTest < ActionDispatch::IntegrationTest
  setup do
    @owner = member("owner")
    @reader = member("reader")
  end

  # redirect_to did not stop the action, and the next line built a second
  # profile, which deletes the one the has_one already holds.
  test "opening the new page or posting it again keeps the creator page there is" do
    profile = CreatorProfile.create!(user: @owner, handle: "keep-#{SecureRandom.hex(3)}", display_name: "Vera", public: true)
    sign_in(@owner)

    get new_my_creator_profile_path
    assert_redirected_to edit_my_creator_profile_path
    assert CreatorProfile.exists?(profile.id)

    post my_creator_profile_path, params: { creator_profile: { handle: "", display_name: "" } }
    assert CreatorProfile.exists?(profile.id)
  end

  test "an anonymous post is on nobody's profile and in no follower's feed" do
    Post.create!(user: @owner, body: "Signert innlegg")
    Post.create!(user: @owner, body: "Hemmelig innlegg", anonymous: true)
    Follow.create!(follower: @reader, followee: @owner)
    sign_in(@reader)

    [ user_path(@owner), feed_posts_path ].each do |path|
      get path
      assert_response :success
      assert_includes response.body, "Signert innlegg"
      refute_includes response.body, "Hemmelig innlegg", path
    end
  end

  test "the writer still finds their own anonymous post in their feed" do
    Post.create!(user: @owner, body: "Hemmelig innlegg", anonymous: true)
    sign_in(@owner)

    get feed_posts_path
    assert_includes response.body, "Hemmelig innlegg"
  end

  test "random pairing never brings back someone who was blocked" do
    Connection.create!(requester: @reader, addressee: @owner, status: "blocked")
    Encounter.pair!(@owner)

    refute_predicate Encounter.pair!(@reader), :matched?
    assert_equal "blocked", Connection.find_by(requester: @reader, addressee: @owner).status
  end

  test "a link page sends its visitors on, and only for links that are shown" do
    profile = CreatorProfile.create!(user: @owner, handle: "links-#{SecureRandom.hex(3)}", display_name: "Vera", public: true)
    page = LinktreePage.create!(creator_profile: profile, slug: "vera-#{SecureRandom.hex(3)}")
    shown = page.linktree_links.create!(title: "Butikk", url: "https://example.com/butikk", position: 0)
    hidden = page.linktree_links.create!(title: "Utkast", url: "https://example.com/utkast", position: 1, visible: false)

    get linktree_link_path(shown)
    assert_redirected_to "https://example.com/butikk"

    get linktree_link_path(hidden)
    assert_response :not_found

    @owner.update!(deletion_scheduled_at: 1.day.from_now)
    get linktree_path(page)
    assert_redirected_to root_path
  end

  test "a link is a web address and nothing in front of one" do
    link = LinktreeLink.new(title: "x", url: "javascript:alert(1)//https://example.com")
    link.validate

    assert link.errors.include?(:url)
  end

  test "an outfit is found by its own name or by a garment in it" do
    item = Item.create!(user: @owner, title: "Rød ullgenser", category: "Tops")
    by_name = Outfit.create!(user: @owner, name: "Rød kveld")
    by_garment = Outfit.create!(user: @owner, name: "Mandag")
    by_garment.outfit_items.create!(item:, position: 0)
    Outfit.create!(user: @owner, name: "Tirsdag")
    sign_in(@owner)

    get outfits_path(q: "Rød")
    assert_response :success
    assert_includes response.body, by_name.name
    assert_includes response.body, by_garment.name
    refute_includes response.body, "Tirsdag"
  end

  test "wearing an outfit counts as wearing its garments" do
    item = Item.create!(user: @owner, title: "Bukse", category: "Bottoms")
    outfit = Outfit.create!(user: @owner, name: "Mandag")
    outfit.outfit_items.create!(item:, position: 0)
    sign_in(@owner)

    post wear_outfit_path(outfit)

    assert_equal 1, item.reload.times_worn
    assert_equal [ outfit.id ], item.wear_logs.pluck(:outfit_id)
  end

  test "starting a session lists no session by someone who left" do
    gone = LiveStream.create!(user: @reader, title: "Borte vekk", status: "scheduled", scheduled_at: 1.day.from_now)
    @reader.update!(deletion_scheduled_at: 1.day.from_now)
    mine = LiveStream.create!(user: @owner, title: "Min time", status: "scheduled", scheduled_at: 1.day.from_now)
    sign_in(@owner)

    patch live_stream_path(mine), params: { start: "1" }, as: :turbo_stream
    assert_response :success
    assert_includes response.body, mine.title
    refute_includes response.body, gone.title
  end

  private

  def member(name)
    User.create!(email_address: "#{name}-#{SecureRandom.hex(4)}@example.no", password: "password123", email_verified_at: Time.current)
  end

  def sign_in(user) = post(session_path, params: { email_address: user.email_address, password: "password123" })
end
