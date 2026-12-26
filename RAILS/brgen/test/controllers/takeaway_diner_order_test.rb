# frozen_string_literal: true

require "test_helper"

# What the diner can do with their own takeaway order: give a tip and choose a
# delivery time on the order form, and call the order off while the kitchen
# has not confirmed it.
class TakeawayDinerOrderTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.current_tenant = @city
    @owner = create_user("td_owner")
    @diner = create_user("td_diner")
    @restaurant = Takeaway::Restaurant.create!(
      user: @owner, name: "Kjøkkenet #{SecureRandom.hex(2)}", address: "Torget 2",
      cuisine_type: "Norwegian", city: @city, active: true, min_order_cents: 0
    )
    @soup = Takeaway::MenuItem.create!(restaurant: @restaurant, name: "Fiskesuppe", price_cents: 18_900, available: true)
  end

  teardown { ActsAsTenant.current_tenant = nil }

  def create_user(name)
    User.strict_loading(false).create!(
      email_address: "#{name}_#{SecureRandom.hex(2)}@brgen.no", password: "password123",
      username: "#{name}_#{SecureRandom.hex(2)}", guest: false, city: @city
    )
  end

  def sign_in_as(user)
    host! "brgen.no"
    post session_path, params: { email_address: user.email_address, password: "password123" }
    host! "takeaway.brgen.no"
  end

  def page = Nokogiri::HTML(response.body)

  test "the order form offers a tip in kroner and an optional delivery time" do
    sign_in_as(@diner)
    get takeaway.new_restaurant_order_path(@restaurant)

    refute_nil page.at_css("input[name='takeaway_order[delivery_address]']"), "the address is not sent where the controller reads it"
    refute_nil page.at_css("input[name='takeaway_order[tip_kroner]']"), "no tip field"
    refute_nil page.at_css("input[type='datetime-local'][name='takeaway_order[scheduled_for]']"), "no delivery time field"
  end

  # The whole body is pinned to the city's zone: the diner picks a city-local
  # wall-clock slot, so both the test's compute and the model's parse have to
  # read the same zone however an earlier test in the serial order left the
  # thread (TakeawayDinerOrderTest failed one hour off, 2026-12-12).
  test "a tip and a delivery time reach the order and the total" do
    Time.use_zone("Europe/Oslo") do
      sign_in_as(@diner)
      later = 2.days.from_now.change(hour: 18, min: 0)

      post takeaway.restaurant_orders_path(@restaurant), params: { takeaway_order: {
        delivery_address: "Strandkaien 1", tip_kroner: "30", scheduled_for: later.strftime("%Y-%m-%dT%H:%M"),
        items: { @soup.id => 1 }
      } }

      order = Takeaway::Order.order(:id).last
      assert_redirected_to takeaway.order_path(order)
      assert_equal 3_000, order.tip_cents
      assert_equal later.to_i, order.scheduled_for.to_i
      assert_equal 18_900 + order.delivery_fee_cents.to_i + 3_000, order.total_cents
    end
  end

  test "an empty tip is no tip" do
    sign_in_as(@diner)
    post takeaway.restaurant_orders_path(@restaurant), params: { takeaway_order: {
      delivery_address: "Strandkaien 1", tip_kroner: "", items: { @soup.id => 1 }
    } }

    assert_equal 0, Takeaway::Order.order(:id).last.tip_cents
  end

  test "dish choices use catalogue prices and remain on the receipt" do
    sauce = @soup.item_options.create!(name: "Aioli", kind: "sauce", price_cents: 1_500)
    extra = @soup.item_options.create!(name: "Brød", kind: "extra", price_cents: 2_000)
    sign_in_as(@diner)

    assert_difference -> { Takeaway::Order.count }, 1 do
      post takeaway.restaurant_orders_path(@restaurant), params: { takeaway_order: {
        delivery_address: "Strandkaien 1", items: { @soup.id => "2" },
        options: { @soup.id => [ sauce.id, extra.id ] }
      } }
    end
    order = Takeaway::Order.order(:id).last
    line = order.order_items.first
    assert_equal 22_400, line.unit_price_cents
    assert_equal 44_800, order.subtotal_cents
    assert_equal [ "Aioli", "Brød" ], line.selected_options.map { |option| option.fetch("name") }

    sauce.update!(name: "Ny aioli", price_cents: 3_000)
    assert_equal "Aioli", line.reload.selected_options.first.fetch("name")
    assert_equal 1_500, line.selected_options.first.fetch("price_cents")
    get takeaway.order_path(order)
    assert_response :success
    assert_includes response.body, "Aioli"
  end

  test "unavailable, foreign, duplicate and multiple sauce choices are rejected" do
    sauce = @soup.item_options.create!(name: "Aioli", kind: "sauce", price_cents: 1_500)
    other_sauce = @soup.item_options.create!(name: "Pesto", kind: "sauce", price_cents: 500)
    sold_out = @soup.item_options.create!(name: "Brød", kind: "extra", available: false)
    other = @restaurant.menu_items.create!(name: "Salat", price_cents: 12_000)
    foreign = other.item_options.create!(name: "Ost", kind: "topping", price_cents: 500)
    sign_in_as(@diner)

    [ [ sold_out.id ], [ foreign.id ], [ sauce.id, sauce.id ], [ sauce.id, other_sauce.id ] ].each do |ids|
      assert_no_difference -> { Takeaway::Order.count } do
        post takeaway.restaurant_orders_path(@restaurant), params: { takeaway_order: {
          delivery_address: "Strandkaien 1", items: { @soup.id => "1" }, options: { @soup.id => ids }
        } }
      end
      assert_response :unprocessable_entity
      assert_includes response.body, I18n.t("takeaway.basket_changed")
    end
  end

  test "a changed basket cannot silently become a smaller order" do
    sign_in_as(@diner)
    unavailable = @restaurant.menu_items.create!(name: "Brød", price_cents: 3_000, available: false)
    another = Takeaway::Restaurant.create!(
      user: @owner, name: "Another kitchen", address: "Torget 4",
      cuisine_type: "Norwegian", city: @city, active: true, min_order_cents: 0
    )
    foreign = another.menu_items.create!(name: "Brød", price_cents: 3_000, available: true)

    [ { unavailable.id => "1" }, { foreign.id => "1" }, { @soup.id => "1.5" },
      { @soup.id => "-1" }, { @soup.id => { bad: "1" } } ].each do |invalid|
      assert_no_difference -> { Takeaway::Order.count } do
        post takeaway.restaurant_orders_path(@restaurant), params: { takeaway_order: {
          delivery_address: "Strandkaien 1", items: { @soup.id => "2" }.merge(invalid)
        } }
      end
      assert_response :unprocessable_entity
      assert_includes response.body, I18n.t("takeaway.basket_changed")
    end
  end

  test "a dish taken off sale disappears from both ordering screens" do
    sign_in_as(@diner)
    get takeaway.restaurant_path(@restaurant)
    assert_response :success
    assert_select "#takeaway_order_items_#{@soup.id}", count: 1

    @soup.update!(available: false)

    get takeaway.restaurant_path(@restaurant)
    assert_response :success
    assert_select "#takeaway_order_items_#{@soup.id}", count: 0
    assert_includes page.at_css("#menu").text, I18n.t("empty.no_menu")

    get takeaway.new_restaurant_order_path(@restaurant)
    assert_response :success
    assert_select "#takeaway_order_items_#{@soup.id}", count: 0
    assert_includes response.body, I18n.t("empty.nothing_available")
  end

  test "the diner cancels a pending order and the kitchen is told" do
    order = place_takeaway_order!(restaurant: @restaurant, user: @diner, item: @soup)
    sign_in_as(@diner)
    get takeaway.order_path(order)
    cancel = page.css("form[action='#{takeaway.order_path(order)}']").find { _1.at_css("input[name='status'][value='cancelled']") }
    refute_nil cancel, "a pending order offers the diner no cancel"
    assert_equal I18n.t("takeaway.cancel_order_confirm"), cancel["data-turbo-confirm"]

    patch takeaway.order_path(order), params: { status: "cancelled" }

    assert_redirected_to takeaway.order_path(order)
    assert_equal "cancelled", order.reload.status
    assert Notification.exists?(user_id: @owner.id, source_type: "Takeaway::Order", source_id: order.id,
                                title: I18n.t("takeaway.diner_cancelled_title", id: order.id))
  end

  test "a confirmed order is the kitchen's, and the diner cannot cancel it" do
    order = place_takeaway_order!(restaurant: @restaurant, user: @diner, item: @soup)
    order.confirm!
    sign_in_as(@diner)

    patch takeaway.order_path(order), params: { status: "cancelled" }

    assert_equal "confirmed", order.reload.status
    assert_equal I18n.t("flash.takeaway.cancel_unavailable"), flash[:alert]
  end

  test "the diner cannot move their order any other way" do
    order = place_takeaway_order!(restaurant: @restaurant, user: @diner, item: @soup)
    sign_in_as(@diner)

    patch takeaway.order_path(order), params: { status: "confirmed" }

    assert_equal "pending", order.reload.status
  end
end
