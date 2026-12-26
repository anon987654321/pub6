# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

# The takeaway controllers the engine's own test/ never reached: reviews,
# favourites, menu items, drivers, and the kitchen's status button.
class TakeawayControllersTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.current_tenant = @city
    @owner = create_user("tc_owner")
    @diner = create_user("tc_diner")
    @restaurant = Takeaway::Restaurant.create!(
      user: @owner, name: "Kjøkkenet #{SecureRandom.hex(2)}", address: "Torget 2",
      cuisine_type: "Norwegian", city: @city, active: true, min_order_cents: 0
    )
    @soup = Takeaway::MenuItem.create!(restaurant: @restaurant, name: "Fiskesuppe", price_cents: 18_900, available: true)
  end

  teardown do
    ActsAsTenant.current_tenant = nil
  end

  def create_user(name)
    User.strict_loading(false).create!(
      email_address: "#{name}@brgen.no", password: "password123", username: name, guest: false, city: @city
    )
  end

  def sign_in_as(user)
    host! "brgen.no"
    post session_path, params: { email_address: user.email_address, password: "password123" }
    host! "takeaway.brgen.no"
  end

  def delivered_order_for(user)
    place_takeaway_order!(restaurant: @restaurant, user: user, item: @soup).tap { |order| order.update_columns(status: "delivered") }
  end

  test "a review needs a signed-in diner" do
    host! "takeaway.brgen.no"

    assert_no_difference -> { Takeaway::Review.count } do
      post takeaway.restaurant_reviews_path(@restaurant), params: { takeaway_review: { rating: 5, body: "God" } }
    end
    assert_response :redirect
  end

  test "a review needs a delivered order from that kitchen" do
    sign_in_as(@diner)

    assert_no_difference -> { Takeaway::Review.count } do
      post takeaway.restaurant_reviews_path(@restaurant), params: { takeaway_review: { rating: 5, body: "God" } }
    end
    assert_redirected_to takeaway.restaurant_path(@restaurant)
    assert_equal I18n.t("flash.takeaway.review_requires_delivery"), flash[:alert]
  end

  test "a diner whose order arrived can review it once" do
    delivered_order_for(@diner)
    sign_in_as(@diner)

    assert_difference -> { Takeaway::Review.count }, 1 do
      post takeaway.restaurant_reviews_path(@restaurant), params: { takeaway_review: { rating: 4, body: "Varm suppe" } }
    end
    assert_equal I18n.t("flash.takeaway.review_saved"), flash[:notice]

    assert_no_difference -> { Takeaway::Review.count } do
      post takeaway.restaurant_reviews_path(@restaurant), params: { takeaway_review: { rating: 1, body: "Igjen" } }
    end
  end

  test "a restaurant is saved and unsaved" do
    sign_in_as(@diner)

    assert_difference -> { Takeaway::FavoriteRestaurant.where(user_id: @diner.id).count }, 1 do
      post takeaway.restaurant_favorite_restaurant_path(@restaurant)
      post takeaway.restaurant_favorite_restaurant_path(@restaurant)
    end
    assert_equal I18n.t("flash.takeaway.restaurant_saved"), flash[:notice]

    assert_difference -> { Takeaway::FavoriteRestaurant.where(user_id: @diner.id).count }, -1 do
      delete takeaway.restaurant_favorite_restaurant_path(@restaurant)
    end
  end

  test "a departing restaurant owner is hidden from public takeaway" do
    @owner.update_columns(deleted_at: Time.current, deletion_scheduled_at: 7.days.from_now)
    host! "takeaway.brgen.no"

    get takeaway.restaurant_path(@restaurant)
    assert_response :not_found

    get takeaway.restaurants_path
    assert_response :success
    refute_includes response.body, @restaurant.name
  end

  test "the owner adds and removes a menu item" do
    sign_in_as(@owner)

    assert_difference -> { @restaurant.menu_items.count }, 1 do
      post takeaway.restaurant_menu_items_path(@restaurant),
           params: { takeaway_menu_item: { name: "Brød", price_cents: 3_000, available: "1" } }
    end
    assert_equal I18n.t("flash.takeaway.menu_item_added"), flash[:notice]

    bread = @restaurant.menu_items.find_by!(name: "Brød")
    assert_difference -> { @restaurant.menu_items.count }, -1 do
      delete takeaway.restaurant_menu_item_path(@restaurant, bread)
    end
  end

  test "kitchen board and printable tickets are private to the restaurant owner" do
    order = place_takeaway_order!(restaurant: @restaurant, user: @diner, item: @soup)
    sign_in_as(@diner)
    get takeaway.restaurant_kitchen_path(@restaurant)
    assert_response :not_found
    get takeaway.ticket_restaurant_kitchen_path(@restaurant, order_id: order.id)
    assert_response :not_found
    patch takeaway.advance_restaurant_kitchen_path(@restaurant),
          params: { order_id: order.id, status: "confirmed" }
    assert_response :not_found
    assert_equal "pending", order.reload.status

    sign_in_as(@owner)
    get takeaway.restaurant_kitchen_path(@restaurant)
    assert_response :success
    assert_includes response.headers["Cache-Control"], "no-store"
    assert_select ".takeaway_kitchen_card", text: /Fiskesuppe/
    get takeaway.ticket_restaurant_kitchen_path(@restaurant, order_id: order.id)
    assert_response :success
    assert_select "main li", text: /Fiskesuppe/
    assert_includes response.headers["Cache-Control"], "no-store"

    patch takeaway.advance_restaurant_kitchen_path(@restaurant),
          params: { order_id: order.id, status: "delivered" }
    assert_equal "pending", order.reload.status
    patch takeaway.advance_restaurant_kitchen_path(@restaurant),
          params: { order_id: order.id, status: "confirmed" }
    assert_redirected_to takeaway.restaurant_kitchen_path(@restaurant)
    assert_equal "confirmed", order.reload.status
  end

  test "only the kitchen owner manages dish options" do
    sign_in_as(@diner)
    assert_no_difference -> { Takeaway::ItemOption.count } do
      post takeaway.restaurant_menu_item_item_options_path(@restaurant, @soup),
           params: { item_option: { name: "Aioli", kind: "sauce", price_cents: 1500 } }
    end
    assert_response :not_found

    sign_in_as(@owner)
    assert_difference -> { Takeaway::ItemOption.count }, 1 do
      post takeaway.restaurant_menu_item_item_options_path(@restaurant, @soup),
           params: { item_option: { name: "Aioli", kind: "sauce", price_cents: 1500 } }
    end
    option = @soup.item_options.find_by!(name: "Aioli")
    sign_in_as(@diner)
    get takeaway.restaurant_path(@restaurant)
    assert_select "input[name=?][form=?]", "takeaway_order[options][#{@soup.id}][]", "takeaway-menu-order"
    delete takeaway.restaurant_menu_item_item_option_path(@restaurant, @soup, option)
    assert_response :not_found
    assert option.reload.available?

    sign_in_as(@owner)
    delete takeaway.restaurant_menu_item_item_option_path(@restaurant, @soup, option)
    assert_not option.reload.available?
  end

  test "removing a dish with order history preserves the original receipt" do
    order = place_takeaway_order!(restaurant: @restaurant, user: @diner, item: @soup)
    line = order.order_items.first
    assert_equal "Fiskesuppe", line.receipt_name
    assert line.historical_name?

    @soup.update!(name: "Ny fiskesuppe", price_cents: 21_000)
    sign_in_as(@owner)
    assert_no_difference -> { Takeaway::MenuItem.count } do
      delete takeaway.restaurant_menu_item_path(@restaurant, @soup)
    end
    assert_redirected_to takeaway.restaurant_path(@restaurant)
    assert_not @soup.reload.available?
    assert_equal "Fiskesuppe", line.reload.receipt_name
    assert_equal 18_900, line.unit_price_cents

    sign_in_as(@diner)
    get takeaway.order_path(order)
    assert_response :success
    assert_select "strong", text: "Fiskesuppe"
  end

  test "an invalid menu item comes back with the reason" do
    sign_in_as(@owner)

    assert_no_difference -> { Takeaway::MenuItem.count } do
      post takeaway.restaurant_menu_items_path(@restaurant), params: { takeaway_menu_item: { name: "Gratis", price_cents: 0 } }
    end
    assert flash[:alert].present?
  end

  test "somebody else's kitchen has no menu to edit" do
    sign_in_as(@diner)

    assert_no_difference -> { Takeaway::MenuItem.count } do
      post takeaway.restaurant_menu_items_path(@restaurant), params: { takeaway_menu_item: { name: "Inntrenger", price_cents: 1_000 } }
    end
    assert_response :not_found
  end

  test "the drivers list names each courier and only the courier edits their row" do
    courier = create_user("tc_courier")
    driver = Takeaway::DeliveryDriver.create!(
      user: courier, vehicle_type: "bicycle", available: true,
      current_lat: 60.3930, current_lng: 5.3250
    )
    sign_in_as(@diner)

    get takeaway.delivery_drivers_path
    assert_response :success
    assert_includes response.body, courier.display_name
    refute_includes response.body, "60.3930"
    refute_includes response.body, "5.3250"

    patch takeaway.delivery_driver_path(driver), params: { delivery_driver: { vehicle_type: "car" } }
    assert_equal "bicycle", driver.reload.vehicle_type

    sign_in_as(courier)
    patch takeaway.delivery_driver_path(driver), params: { delivery_driver: { vehicle_type: "car" } }
    assert_equal "car", driver.reload.vehicle_type
    assert_equal I18n.t("takeaway.driver_updated"), flash[:notice]
  end

  test "a departing courier is hidden and not eligible for dispatch" do
    courier = create_user("tc_leaving_courier")
    driver = Takeaway::DeliveryDriver.create!(
      user: courier, vehicle_type: "bicycle", available: true, current_lat: 60.39, current_lng: 5.32
    )
    courier.update_columns(deleted_at: Time.current, deletion_scheduled_at: 7.days.from_now)

    host! "takeaway.brgen.no"
    get takeaway.delivery_drivers_path
    assert_response :success
    refute_includes response.body, courier.display_name

    assert_nil Takeaway::DeliveryDriver.nearest_free(60.39, 5.32, 10)
    get takeaway.delivery_driver_path(driver)
    assert_response :not_found
  end

  test "the kitchen cannot skip a step, and is told why" do
    order = place_takeaway_order!(restaurant: @restaurant, user: @diner, item: @soup)
    sign_in_as(@owner)

    patch takeaway.order_path(order), params: { status: "delivered" }

    assert_redirected_to takeaway.order_path(order)
    assert_equal "pending", order.reload.status
    assert flash[:alert].present?
  end

  test "both order forms lock their submit button" do
    sign_in_as(@diner)

    get takeaway.new_restaurant_order_path(@restaurant)
    assert_select "form[data-controller~='form-submit'][data-action*='submit->form-submit#lock']"

    get takeaway.restaurant_path(@restaurant)
    assert_select "form[data-controller~='form-submit'][data-action*='submit->form-submit#lock']"
  end

  test "the restaurant page leads on the delivery fee and lists each dish as a priced tile" do
    sign_in_as(@diner)

    get takeaway.restaurant_path(@restaurant)
    assert_select ".store_breadcrumb a[href=?]", takeaway.restaurants_path(cuisine: "Norwegian")
    assert_select ".store_buybox .store_buybox_price", text: /#{Regexp.escape(@restaurant.delivery_fee_display)}/
    assert_select "#menu .deal_card .deal_price", text: @soup.price_display
    assert_select "#menu .deal_card input.qty_field[name=?]", "takeaway_order[items][#{@soup.id}]"
  end

  test "menu quantities belong to checkout rather than allergen forms" do
    sign_in_as(@owner)
    @restaurant.update!(min_order_cents: 20_000)

    get takeaway.restaurant_path(@restaurant)
    assert_response :success
    assert_select "#menu[data-controller~='takeaway-total']" do
      assert_select "form#takeaway-menu-order[action=?]", takeaway.restaurant_orders_path(@restaurant), count: 1
      assert_select "input.qty_field[form='takeaway-menu-order'][data-price-cents='18900']", count: 1
      assert_select "form input.qty_field", count: 0
      # What the dish contains, what it is, and taking it off.
      assert_select "form[action=?]", takeaway.restaurant_menu_item_path(@restaurant, @soup), count: 3
      assert_select "[data-takeaway-total-target='subtotal']", count: 1
      assert_select "[data-takeaway-total-target='shortfall']", count: 1
    end
  end

  test "cuisine and sort controls keep the restaurant location search" do
    host! "markedsplass.brgen.no"
    search = {
      q: "suppe", cuisine: "Norwegian", lat: "60.39", lng: "5.32",
      radius_km: "12", sort: "delivery_fee", page: "4"
    }

    get "/food", params: search

    assert_response :success
    assert_select "nav.deal_cats a[href=?]",
                  takeaway.restaurants_path(search.except(:cuisine, :page))
    assert_select "nav.deal_cats a[href=?]",
                  takeaway.restaurants_path(search.except(:page))
    assert_select "nav.store_pills a[href=?]",
                  takeaway.restaurants_path(search.except(:page).merge(sort: "minimum_order"))
  end

  test "restaurant discovery sorts by recorded delivery fee and minimum order" do
    low_fee = Takeaway::Restaurant.create!(
      user: @owner, name: "Low fee #{SecureRandom.hex(3)}", address: "Fee Street 1",
      cuisine_type: "Pizza", city: @city, active: true, delivery_fee_cents: 100, min_order_cents: 5_000
    )
    high_fee = Takeaway::Restaurant.create!(
      user: @owner, name: "High fee #{SecureRandom.hex(3)}", address: "Fee Street 2",
      cuisine_type: "Pizza", city: @city, active: true, delivery_fee_cents: 350, min_order_cents: 2_000
    )
    low_minimum = Takeaway::Restaurant.create!(
      user: @owner, name: "Low minimum #{SecureRandom.hex(3)}", address: "Order Street 1",
      cuisine_type: "Pizza", city: @city, active: true, delivery_fee_cents: 400, min_order_cents: 1_000
    )
    high_minimum = Takeaway::Restaurant.create!(
      user: @owner, name: "High minimum #{SecureRandom.hex(3)}", address: "Order Street 2",
      cuisine_type: "Pizza", city: @city, active: true, delivery_fee_cents: 100, min_order_cents: 8_000
    )
    unknown_values = Takeaway::Restaurant.create!(
      user: @owner, name: "Unstated fees #{SecureRandom.hex(3)}", address: "Order Street 3",
      cuisine_type: "Pizza", city: @city, active: true, delivery_fee_cents: nil, min_order_cents: nil
    )

    host! "markedsplass.brgen.no"
    get "/food", params: { sort: "delivery_fee" }
    assert_response :success
    fee_hrefs = Nokogiri::HTML(response.body).css(".deal_card.restaurant .deal_card_hit").map { |link| link["href"] }
    assert_operator fee_hrefs.index("/food/restaurants/#{low_fee.to_param}"), :<,
                    fee_hrefs.index("/food/restaurants/#{high_fee.to_param}")
    assert_operator fee_hrefs.index("/food/restaurants/#{low_fee.to_param}"), :<,
                    fee_hrefs.index("/food/restaurants/#{unknown_values.to_param}")
    assert_select "nav.store_pills a[aria-current=page]", text: I18n.t("takeaway.sorts.delivery_fee")

    get "/food", params: { sort: "minimum_order" }
    assert_response :success
    minimum_hrefs = Nokogiri::HTML(response.body).css(".deal_card.restaurant .deal_card_hit").map { |link| link["href"] }
    assert_operator minimum_hrefs.index("/food/restaurants/#{low_minimum.to_param}"), :<,
                    minimum_hrefs.index("/food/restaurants/#{high_minimum.to_param}")
    assert_operator minimum_hrefs.index("/food/restaurants/#{low_minimum.to_param}"), :<,
                    minimum_hrefs.index("/food/restaurants/#{unknown_values.to_param}")
    assert_select "nav.store_pills a[aria-current=page]", text: I18n.t("takeaway.sorts.minimum_order")
  end

  test "the cost-sorted list distinguishes open closed and unlisted kitchen hours" do
    instant = Time.zone.local(2026, 12, 22, 12)
    opened = @restaurant
    closed = Takeaway::Restaurant.create!(
      user: @owner, city: @city, name: "Closed kitchen", address: "Torget 3",
      cuisine_type: "Norwegian", active: true
    )
    unlisted = Takeaway::Restaurant.create!(
      user: @owner, city: @city, name: "No hours kitchen", address: "Torget 4",
      cuisine_type: "Norwegian", active: true
    )
    opened.opening_hours.create!(weekday: instant.wday, opens_minute: 600, closes_minute: 840)
    closed.opening_hours.create!(weekday: instant.wday, opens_minute: 840, closes_minute: 1080)
    host! "takeaway.brgen.no"

    travel_to(instant) { get takeaway.restaurants_path, params: { sort: "delivery_fee" } }

    assert_response :success
    { opened => :open_now, closed => :closed_now, unlisted => :hours_unlisted }.each do |restaurant, status|
      assert_select "a[href=?]", takeaway.restaurant_path(restaurant) do
        assert_select ".deal_price", count: 1
        assert_select ".deal_meta", text: I18n.t("takeaway.#{status}", locale: :nb), count: 1
      end
    end
  end

  test "advancing a guest's order sends no push to the guest" do
    host! "takeaway.brgen.no"
    post takeaway.restaurant_orders_path(@restaurant),
         params: { takeaway_order: { delivery_address: "Torget 9", items: { @soup.id => 1 } } }
    order = Takeaway::Order.order(:id).last
    guest = User.find(order.user_id)
    assert guest.guest?, "the order should belong to the guest the request minted"
    assert_equal guest.id, Takeaway::OrderItem.find_by!(order_id: order.id).user_id
    PushSubscription.create!(user: guest, endpoint: "https://push.example/guest", p256dh: "p", auth: "a")

    reset!
    sign_in_as(@owner)
    patch takeaway.order_path(order)
    assert_redirected_to takeaway.order_path(order)
    assert_equal "confirmed", order.reload.status

    notification = Notification.where(user_id: guest.id).order(:id).last
    assert notification, "the status change should still record a notification"
    vapid_before = Rails.application.config.x.vapid
    Rails.application.config.x.vapid = { subject: "mailto:a@b.c", public_key: "x", private_key: "y" }
    sent = []
    Webpush.stub(:payload_send, ->(**kw) { sent << kw[:endpoint] }) do
      Shared::WebPushJob.new.perform(notification_id: notification.id)
    end
    assert_empty sent
  ensure
    Rails.application.config.x.vapid = vapid_before
  end
  test "restaurant owners can set opening hours before publishing a menu-ready kitchen" do
    draft = Takeaway::Restaurant.create!(
      user: @owner, name: "Draft kitchen #{SecureRandom.hex(2)}", address: "Torget 4",
      cuisine_type: "Norwegian", city: @city, active: false, min_order_cents: 0
    )
    draft.menu_items.create!(name: "Dagens", price_cents: 12_000, available: true)
    sign_in_as(@owner)

    get takeaway.edit_restaurant_path(draft)
    assert_response :success
    assert_select 'input[name="opening_hours[1][opens_at]"]'
    assert_select 'input[name="opening_hours[1][closes_at]"]'
    assert_select 'input[name="opening_hours[1][closed]"]'

    patch takeaway.restaurant_path(draft), params: {
      restaurant: { active: "1" },
      opening_hours: {
        "1" => { opens_at: "11:00", closes_at: "02:00" },
        "2" => { closed: "1" },
        "3" => { closed: "1" },
        "4" => { closed: "1" },
        "5" => { closed: "1" },
        "6" => { closed: "1" },
        "0" => { closed: "1" },
      },
    }

    assert_redirected_to takeaway.restaurant_path(draft)
    assert_predicate draft.reload, :active?
    monday = draft.opening_hours.find_by!(weekday: 1)
    assert_equal 11 * 60, monday.opens_minute
    assert_equal 26 * 60, monday.closes_minute

    patch takeaway.restaurant_path(draft), params: {
      restaurant: { active: "1" }, opening_hours: { "2" => { opens_at: "12:00", closes_at: "16:00" } }
    }
    assert_redirected_to takeaway.restaurant_path(draft)
    assert_equal 26 * 60, monday.reload.closes_minute
    assert_equal 16 * 60, draft.opening_hours.find_by!(weekday: 2).closes_minute
  end

  test "invalid opening times are rejected without saving partial hours" do
    draft = Takeaway::Restaurant.create!(
      user: @owner, name: "Bad hours #{SecureRandom.hex(2)}", address: "Torget 6",
      cuisine_type: "Norwegian", city: @city, active: false, min_order_cents: 0
    )
    sign_in_as(@owner)

    patch takeaway.restaurant_path(draft), params: {
      restaurant: { active: "0" },
      opening_hours: { "1" => { opens_at: "9:00", closes_at: "17:00" } },
    }

    assert_response :unprocessable_entity
    assert_includes response.body, I18n.t("takeaway.opening_hours_invalid_time")
    assert_equal 0, Takeaway::OpeningHour.where(restaurant_id: draft.id).count
  end

  test "a kitchen cannot publish until it has an available menu item and opening hours" do
    draft = Takeaway::Restaurant.create!(
      user: @owner, name: "Empty draft #{SecureRandom.hex(2)}", address: "Torget 5",
      cuisine_type: "Norwegian", city: @city, active: false, min_order_cents: 0
    )
    sign_in_as(@owner)

    patch takeaway.restaurant_path(draft), params: { restaurant: { active: "1" } }

    assert_response :unprocessable_entity
    assert_not draft.reload.active?
    assert_includes response.body, I18n.t("takeaway.publish_needs_menu_and_hours")
  end

  test "closing a restaurant with order history keeps receipts and blocks hard deletion" do
    order = place_takeaway_order!(restaurant: @restaurant, user: @diner, item: @soup)
    sign_in_as(@owner)

    assert_no_difference "Takeaway::Order.count" do
      delete takeaway.restaurant_path(@restaurant)
    end

    assert_redirected_to takeaway.restaurants_path
    assert_not @restaurant.reload.active?
    assert Takeaway::Order.exists?(order.id), "closing a kitchen must not erase its order history"

    refute @restaurant.destroy, "a restaurant with orders must refuse hard deletion"
    assert_predicate @restaurant.errors[:base], :any?,
                     "refusing deletion must explain why"
    assert Takeaway::Order.exists?(order.id)
  end

  def restaurant_fields(**changes)
    { name: "Nytt sted", address: "Torget 5", cuisine_type: "Norwegian", delivery_radius_km: 4 }.merge(changes)
  end

  # The form asked for a city as text. City is a record the page already knows,
  # so a filled field raised AssociationTypeMismatch.
  test "the owner opens a restaurant, with the radius they deliver to" do
    sign_in_as(@diner)
    get takeaway.new_restaurant_path

    assert_select "[name='restaurant[city]']", 0

    post takeaway.restaurants_path, params: { restaurant: restaurant_fields }
    restaurant = Takeaway::Restaurant.find_by!(name: "Nytt sted")

    assert_redirected_to takeaway.restaurant_path(restaurant)
    assert_equal 4, restaurant.delivery_radius_km
    assert_equal @city.id, restaurant.city_id
    get takeaway.edit_restaurant_path(restaurant)

    assert_select "[name='restaurant[city]']", 0
  end

  test "a restaurant without a name comes back with the reason" do
    sign_in_as(@diner)

    assert_no_difference -> { Marketplace::Store.count } do
      post takeaway.restaurants_path, params: { restaurant: restaurant_fields(name: "") }
    end
    assert_response :unprocessable_entity
    assert_select "section.errors li", /#{Takeaway::Restaurant.human_attribute_name(:name)}/
    assert_select "[name='restaurant[address]'][value='Torget 5']"
  end

  test "the kitchen types a dish's price in kroner and keeps its allergens" do
    @soup.update!(allergens: %w[fish])
    sign_in_as(@owner)
    patch takeaway.restaurant_menu_item_path(@restaurant, @soup),
          params: { takeaway_menu_item: { name: "Fiskesuppe", price_kroner: "199,50", description: "Med brød" } }

    dish = Takeaway::MenuItem.find(@soup.id)
    assert_equal [ "Fiskesuppe", 19_950, %w[fish] ], [ dish.name, dish.price_cents, dish.allergens ]
  end

  test "a delivery fee is typed in kroner" do
    sign_in_as(@owner)
    patch takeaway.restaurant_path(@restaurant), params: { restaurant: { delivery_fee_kroner: "49", min_order_kroner: "150" } }

    assert_equal [ 4_900, 15_000 ], Takeaway::Restaurant.where(id: @restaurant.id).pick(:delivery_fee_cents, :min_order_cents)
  end
end
