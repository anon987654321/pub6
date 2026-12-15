# frozen_string_literal: true

require "test_helper"

# A wardrobe its owner opened is for looking at: the buttons, the prices and
# what the owner feels about a garment stay with the owner.
class SharedWardrobeViewTest < ActionDispatch::IntegrationTest
  setup do
    @owner = member("eier")
    visibility("wardrobe_public")
    @item = Item.create!(user: @owner, title: "Ullfrakk", category: "Outerwear", price: 4321, times_worn: 2,
                         purchase_date: Date.new(2024, 3, 1), life_phase: "current_self")
    @outfit = Outfit.create!(user: @owner, name: "Vinter")
    OutfitItem.create!(outfit: @outfit, item: @item)
  end

  test "a visitor sees the garment and none of the owner's controls" do
    sign_in member("gjest")
    get item_path(@item)

    assert_response :success
    assert_select "h1", "Ullfrakk"
    assert_select ".danger_zone, .item_detail_actions, form[action=?]", item_affiliate_links_path(@item), count: 0
    assert_no_match(/4\s?321/, response.body)

    get outfit_path(@outfit)
    assert_response :success
    assert_select ".item_card_actions, [data-controller='outfit-sortable'], form[action=?]", wear_outfit_path(@outfit),
                  count: 0
    assert_select "a[href=?]", edit_outfit_path(@outfit), count: 0
  end

  test "the owner keeps them" do
    sign_in @owner
    get item_path(@item)
    assert_select ".danger_zone", 1
    assert_match(/4\s?321/, response.body.tr(" ", " "))

    get outfit_path(@outfit)
    assert_select "[data-controller='outfit-sortable'] .item_card_actions", 1
    assert_select "form[action=?]", wear_outfit_path(@outfit), 1
  end

  test "a block closes an open wardrobe" do
    guest = member("blokkert")
    Connection.create!(requester: @owner, addressee: guest).block!
    sign_in guest
    get item_path(@item)

    assert_redirected_to items_path
  end

  test "a creator page links only to garments that will open" do
    profile = CreatorProfile.create!(user: @owner, handle: "eier", display_name: "Eier", public: true)
    CreatorWardrobeItem.create!(creator_profile: profile, item: @item, position: 1)
    sign_in member("leser")

    get creator_profile_path(handle: "eier")
    assert_select ".item_grid a[href=?]", item_path(@item), 1

    visibility("wardrobe_private")
    get creator_profile_path(handle: "eier")
    assert_select ".item_grid", text: /Ullfrakk/
    assert_select ".item_grid a", 0
  end

  private

  def visibility(level) = PrivacySetting.find_or_create_by!(user: @owner).update!(wardrobe_visibility: level)

  def member(name)
    User.strict_loading(false).create!(email_address: "#{name}-#{SecureRandom.hex(3)}@example.no", password: "password123")
  end

  def sign_in(user)
    post session_path, params: { email_address: user.email_address, password: "password123" }
  end
end
