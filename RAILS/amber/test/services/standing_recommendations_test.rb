# frozen_string_literal: true

require "test_helper"

# A recommendation stands while it is true.
class StandingRecommendationsTest < ActionDispatch::IntegrationTest
  setup do
    @owner = User.strict_loading(false).create!(email_address: "raad-#{SecureRandom.hex(4)}@example.no", password: "password123")
  end

  test "a gap is recommended once, and not after it is filled" do
    I18n.with_locale(:nb) { WardrobeGap.new(@owner).create_recommendations! }
    I18n.with_locale(:en) { WardrobeGap.new(@owner).create_recommendations! }
    standing = -> { Recommendation.active.where(user: @owner, kind: "purchase_gap").map { |row| row.metadata["key"] } }
    assert_equal standing.call.uniq, standing.call
    assert_includes standing.call, "category:Outerwear"

    Item.create!(user: @owner, title: "Regnjakke", category: "Outerwear", color: "svart")
    WardrobeGap.new(@owner).create_recommendations!
    assert_not_includes standing.call, "category:Outerwear"
    assert_not_includes standing.call, "connector:weather_layer"
  end

  test "a garment taken out of the box is no longer asked about" do
    item = Item.create!(user: @owner, title: "Genser", category: "Tops", lifecycle_state: "declutter_box",
                        metadata: { declutter_box_at: 40.days.ago.to_date.iso8601 })
    DeclutterHygieneJob.perform_now
    asked = Recommendation.active.where(user: @owner, kind: "declutter")
    assert_equal 1, asked.count
    assert_not_equal I18n.with_locale(:nb) { asked.first.text }, I18n.with_locale(:en) { asked.first.text }

    item.update!(lifecycle_state: "active")
    DeclutterHygieneJob.perform_now
    assert_equal 0, asked.count
  end

  test "the garment page opens its condition, once recorded the same record" do
    item = Item.create!(user: @owner, title: "Støvler", category: "Shoes")
    post session_path, params: { email_address: @owner.email_address, password: "password123" }
    get item_path(item)
    assert_select "a[href=?]", new_wardrobe_item_path(item_id: item.id)

    get new_wardrobe_item_path(item_id: item.id)
    assert_select "select[name='wardrobe_item[item_id]'] option[selected][value=?]", item.id.to_s
    assert_select "option[value=worn]", text: I18n.t("advice.conditions.worn")

    record = WardrobeItem.create!(user: @owner, item:, condition: "worn")
    get new_wardrobe_item_path(item_id: item.id)
    assert_redirected_to edit_wardrobe_item_path(record)

    get analytics_wardrobe_items_path
    assert_select "#viz-category-mix-title"
    assert_select "a[href=?]", items_path(category: "Shoes")
  end
end
