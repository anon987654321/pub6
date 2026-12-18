# frozen_string_literal: true

require "test_helper"

# The category select hid the cards already loaded, so every page infinite
# scroll appended came in unfiltered; the analytics chips counted garments
# without opening them; the counters summed the loaded page and changed as it
# grew; and the seasonal moves neither counted what they moved nor asked first.
class WardrobeFiltersTest < ActionDispatch::IntegrationTest
  setup do
    email = "filters-#{SecureRandom.hex(4)}@example.test"
    @user = User.strict_loading(false).create!(email_address: email, password: "password")
    post session_path, params: { email_address: email, password: "password" }
    @coat = @user.items.create!(title: "Wool coat", category: "Outerwear", times_worn: 0)
    @shirt = @user.items.create!(title: "Linen shirt", category: "Tops", times_worn: 7, spark_joy: true)
  end

  test "the category filter is applied by the server, on later pages too" do
    get items_path(category: "Tops")
    assert_select "#items article.item_card", 1
    assert_select "#items article##{ActionView::RecordIdentifier.dom_id(@shirt)}"
    assert_select "form[action=?][method=get] select[name=category] option[selected][value=Tops]", items_path

    24.times { |n| @user.items.create!(title: "Shirt #{n}", category: "Tops") }
    @user.items.create!(title: "Last shirt", category: "Tops", created_at: 1.year.ago)
    get items_path(category: "Tops")
    next_page = css_select("#amber-items-sentinel a[rel=next]").first["href"]
    get next_page
    assert_select "#items article.item_card", 1
    assert_select "#items", text: /Last shirt/
  end

  test "the analytics chips open the garments they count" do
    get items_path
    assert_select "a.chip[href=?]", items_path(lifecycle: "all", usage: "never_worn")
    assert_select "a.chip[href=?]", items_path(lifecycle: "box")

    get items_path(lifecycle: "all", usage: "never_worn")
    assert_select "#items article.item_card", 1
    assert_select "#items article##{ActionView::RecordIdentifier.dom_id(@coat)}"
  end

  test "search submits the selected wardrobe filters" do
    get items_path(lifecycle: "all", usage: "never_worn", category: "Outerwear")
    assert_response :success
    assert_select ".search form[action=?][method=get]", items_path, 1 do
      assert_select "input[type=hidden][name=lifecycle][value=all]", 1
      assert_select "input[type=hidden][name=usage][value=never_worn]", 1
      assert_select "input[type=hidden][name=category][value=Outerwear]", 1
    end

    get items_path
    assert_response :success
    assert_select ".search form[action=?][method=get]", items_path, 1 do
      assert_select "input[type=hidden][name=lifecycle][value=active]", 1
      assert_select "input[name=usage], input[name=category]", 0
    end
  end

  test "the counters count the whole filtered wardrobe" do
    get items_path
    assert_select ".tag", text: I18n.t("items.wears_total", count: 7)
    assert_select ".tag", text: I18n.t("items.joy_keepers", count: 1)
    assert_select ".tag", text: I18n.t("items.categories", count: 2)
  end

  test "the seasonal moves say how many garments moved, and archiving asks first" do
    get items_path
    question = I18n.t("items.confirm_archive_seasonal")
    assert_select "form[action=?][data-turbo-confirm=?]", archive_seasonal_items_path, question

    post archive_seasonal_items_path
    assert_equal I18n.t("flash.out_of_season_archived", count: 0), flash[:notice]
  end
end
