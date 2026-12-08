# frozen_string_literal: true

require "test_helper"

# The wardrobe's cards and the item page are named for what they are, not for
# how they look: no "luxury" class, and the card's actions take their size
# from where they sit rather than from a button-small class on each.
class WardrobeClassNamesTest < ActionDispatch::IntegrationTest
  setup do
    email = "classes-#{SecureRandom.hex(4)}@example.test"
    @user = User.strict_loading(false).create!(email_address: email, password: "password")
    post session_path, params: { email_address: email, password: "password" }
    @item = @user.items.create!(title: "Wool coat", category: "Outerwear", color: "navy")
  end

  test "the item card's actions sit in item_card_actions and carry no size class" do
    get items_path
    assert_response :success
    card = "article.item_card.item_card__wardrobe##{ActionView::RecordIdentifier.dom_id(@item)}"
    assert_select "#{card} nav.item_card_actions form[action=?] button", wear_item_path(@item)
    assert_select "#{card} nav.item_card_actions a[href=?]", edit_item_path(@item)
    assert_select "#{card} .button-small", 0
    assert_select ".item_grid__wardrobe"
  end

  test "creator showcase actions use contextual sizing" do
    root = Rails.root.join("app/views/creator_profiles")
    %w[edit show].each do |name|
      refute_includes root.join("#{name}.html.erb").read, "button-small"
    end
    scss = Rails.root.join("app/assets/stylesheets/application.scss").read
    assert_includes scss, ".creator_profile_header > .button,"
    assert_includes scss, ".creator_showcase_list .button,"
  end

  test "declutter and item actions use contextual sizing" do
    root = Rails.root.join("app/views")
    %w[declutter/index declutter/review items/show].each do |name|
      refute_includes root.join("#{name}.html.erb").read, "button-small"
    end
    scss = Rails.root.join("app/assets/stylesheets/application.scss").read
    %w[overdue_challenges declutter_destinations last_chance_outfits item_affiliate_links].each do |context|
      assert_includes scss, ".#{context} .button,"
    end
  end

  test "the stylesheet sizes the card's actions by where they sit" do
    scss = Rails.root.join("app/assets/stylesheets/application.scss").read
    # The rule sits inside @layer base, so its selectors are indented.
    compact = scss[/^[ \t]*\.search_form > \.button,\n(?:.*,\n)*.*\{[^}]*\}/]
    assert compact, "the compact button rule is gone"
    assert_includes compact, ".item_card_actions :is(a, button)"
    assert_includes compact, "min-height: var(--tap-min)"
  end

  test "the item page names its photos, facts and actions" do
    @item.photos.attach(io: StringIO.new("photo"), filename: "coat.jpg", content_type: "image/jpeg")
    get item_path(@item)
    assert_response :success
    assert_select "article.item_detail.item_detail__wardrobe > .item_detail_layout" do
      assert_select ".item_detail_photos"
      assert_select ".item_detail_facts h1.item_detail_title", text: "Wool coat"
    end
    assert_select "dl.item_detail_fact_list"
    assert_select "nav.item_detail_actions"
  end

  test "no wardrobe page names a class after a look" do
    outfit = Outfit.create!(user: @user, name: "Autumn")
    [ items_path, item_path(@item), outfits_path, outfit_path(outfit), user_path(@user) ].each do |path|
      get path
      assert_response :success, path
      assert_select "[class*=luxury]", 0, "#{path} still names a class luxury"
    end
  end
end
