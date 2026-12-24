# frozen_string_literal: true

require "application_system_test_case"

# The takeaway order form says how far the chosen food is from the kitchen's
# minimum as the diner changes quantities, before the server's below_minimum
# error would.
class TakeawayOrderTotalTest < ApplicationSystemTestCase
  include CityHostSystemTest

  setup do
    Brgen::CitySeed.sync! if City.table_exists? && !City.exists?(domain: "brgen.no")
    @city = City.find_by!(domain: "brgen.no")
    @diner = User.strict_loading(false).create!(
      email_address: "tt_diner_#{SecureRandom.hex(2)}@brgen.no", password: "password123",
      username: "tt_diner_#{SecureRandom.hex(2)}", guest: false, city: @city
    )
    @owner = User.strict_loading(false).create!(
      email_address: "tt_owner_#{SecureRandom.hex(2)}@brgen.no", password: "password123",
      username: "tt_owner_#{SecureRandom.hex(2)}", guest: false, city: @city
    )
    ActsAsTenant.with_tenant(@city) do
      @restaurant = Takeaway::Restaurant.create!(
        user: @owner, name: "Suppekjøkkenet #{SecureRandom.hex(2)}", address: "Torget 2",
        cuisine_type: "Norwegian", city: @city, active: true, min_order_cents: 25_000
      )
      @soup = Takeaway::MenuItem.create!(restaurant: @restaurant, name: "Fiskesuppe", price_cents: 18_900, available: true)
    end
  end

  def folded(text) = text.gsub(/[[:space:]]/, " ")

  test "quick-add and removal update the same basket on menu and checkout" do
    sign_in_on_city(@diner)
    [ "/restaurants/#{@restaurant.to_param}", "/restaurants/#{@restaurant.to_param}/orders/new" ].each do |path|
      visit_city("takeaway", path)
      field = "takeaway_order_items_#{@soup.id}"
      subtotal = ->(cents) { folded(I18n.t("takeaway.subtotal", amount: Shared::MoneyDisplay.format(cents))) }
      within(".takeaway_quantity") do
        find("button[data-step='up']").click
        assert_field field, with: "1"
        find("button[data-step='up']").click
        assert_field field, with: "2"
      end
      assert wait_until { folded(find(".order_running_total").text).include?(subtotal.call(37_800)) }

      within(".takeaway_quantity") do
        3.times { find("button[data-step='down']").click }
        assert_field field, with: "0"
      end
      assert wait_until { folded(find(".order_running_total").text).include?(subtotal.call(0)) }
    end
  end

  test "the draft survives navigation and clears when an order is placed" do
    sign_in_on_city(@diner)
    menu = "/restaurants/#{@restaurant.to_param}"
    checkout = "#{menu}/orders/new"
    field = "takeaway_order_items_#{@soup.id}"

    visit_city("takeaway", menu)
    fill_in field, with: "2"
    visit_city("takeaway", checkout)
    assert_field field, with: "2"
    visit_city("takeaway", menu)
    assert_field field, with: "2"

    fill_in "takeaway_order_delivery_address", with: "Torget 8"
    click_button I18n.t("takeaway.place_order")
    assert wait_until { page.has_css?("[data-takeaway-total-clear-basket-value='true']", visible: :all) }
    assert wait_until {
      page.evaluate_script("sessionStorage.getItem(#{("brgen:takeaway:basket:#{@diner.id}:#{@restaurant.id}").to_json})").nil?
    }

    visit_city("takeaway", menu)
    assert_field field, with: "0"
  end

  test "customization prices and selections survive navigation" do
    sauce = @soup.item_options.create!(name: "Aioli", kind: "sauce", price_cents: 1_500)
    extra = @soup.item_options.create!(name: "Brød", kind: "extra", price_cents: 2_000)
    sign_in_on_city(@diner)
    menu = "/restaurants/#{@restaurant.to_param}"

    visit_city("takeaway", menu)
    answer_first_visit
    fill_in "takeaway_order_items_#{@soup.id}", with: "2"
    find(".takeaway_options summary").click
    check "takeaway_option_#{sauce.id}"
    check "takeaway_option_#{extra.id}"

    expected = folded(I18n.t("takeaway.subtotal", amount: Shared::MoneyDisplay.format(44_800)))
    assert wait_until { folded(find(".order_running_total").text).include?(expected) }
    visit_city("takeaway", "#{menu}/orders/new")
    assert_field "takeaway_order_items_#{@soup.id}", with: "2"
    assert_checked_field "takeaway_option_#{sauce.id}"
    assert_checked_field "takeaway_option_#{extra.id}"
    assert wait_until { folded(find(".order_running_total").text).include?(expected) }
  end

  test "the subtotal and the distance to the minimum follow the quantities" do
    sign_in_on_city(@diner)
    visit_city("takeaway", "/restaurants/#{@restaurant.to_param}/orders/new")

    shortfall = ->(cents) { folded(I18n.t("takeaway.minimum_shortfall", amount: Shared::MoneyDisplay.format(cents))) }
    subtotal = ->(cents) { folded(I18n.t("takeaway.subtotal", amount: Shared::MoneyDisplay.format(cents))) }
    line = -> { folded(find(".order_running_total").text) }

    assert_includes line.call, shortfall.call(25_000)

    fill_in "takeaway_order_items_#{@soup.id}", with: "1"
    assert wait_until { line.call.include?(shortfall.call(6_100)) }, "the shortfall did not follow one soup: #{line.call}"
    assert_includes line.call, subtotal.call(18_900)

    fill_in "takeaway_order_items_#{@soup.id}", with: "2"
    assert wait_until { line.call.include?(I18n.t("takeaway.minimum_reached")) }, "the minimum was not reached at two: #{line.call}"
    assert_includes line.call, subtotal.call(37_800)
  end

  def with_mobile_viewport
    page.driver.browser.manage.window.resize_to(390, 844)
    yield
  ensure
    page.driver.browser.manage.window.resize_to(1400, 1000)
  end

  test "mobile menu keeps category jumps and live basket totals" do
    ActsAsTenant.with_tenant(@city) do
      starters = Takeaway::MenuCategory.create!(restaurant: @restaurant, name: "Forretter")
      @soup.update!(menu_category: starters)
      sides = Takeaway::MenuCategory.create!(restaurant: @restaurant, name: "Tilbehør")
      Takeaway::MenuItem.create!(restaurant: @restaurant, name: "Brød", price_cents: 4_900,
                                 available: true, menu_category: sides, allergens: [])
    end
    sign_in_on_city(@diner)
    with_mobile_viewport do
      visit_city("takeaway", "/restaurants/#{@restaurant.to_param}")
      answer_first_visit
      assert_selector ".takeaway_menu_jumps", visible: :all
      assert_selector ".takeaway_menu_jumps .deal_cat", count: 2
      assert_selector ".takeaway_basket_bar", visible: :all
      quantity = find("#takeaway_order_items_#{@soup.id}").ancestor(".takeaway_quantity")
      within(quantity) { find("button[data-step='up']").click }
      expected = folded(I18n.t("takeaway.subtotal", amount: Shared::MoneyDisplay.format(18_900)))
      assert wait_until { folded(find(".order_running_total").text).include?(expected) }
    end
  end

  test "mobile owner sees allergen fields independently of the basket form" do
    sign_in_on_city(@owner)
    with_mobile_viewport do
      visit_city("takeaway", "/restaurants/#{@restaurant.to_param}")
      answer_first_visit
      find(".menu_item_allergens_edit summary").click
      assert_selector ".menu_item_allergens_edit form", visible: :all
      assert_selector ".menu_item_allergen_fields"
      assert_no_selector "#takeaway-menu-order .menu_item_allergen_fields"
      check "allergens_stated_#{@soup.id}"
      assert_checked_field "allergens_stated_#{@soup.id}"
    end
  end
end
