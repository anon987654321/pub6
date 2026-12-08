# frozen_string_literal: true

require "test_helper"

# Cuisine is stored as an English key and was printed as stored, so a
# Norwegian reader saw "Norwegian" on the campaign badge, the cuisine rail,
# every card and the restaurant page.
class TakeawayCuisineLabelsTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.current_tenant = @city
    owner = User.strict_loading(false).create!(
      email_address: "cuisine_owner@brgen.no", password: "password123", username: "cuisine_owner",
      guest: false, city: @city
    )
    @restaurant = Takeaway::Restaurant.create!(
      user: owner, name: "Label Kitchen", address: "Marken 41",
      cuisine_type: "Norwegian", city: @city, active: true, min_order_cents: 0
    )
    host! "takeaway.brgen.no"
  end

  teardown { ActsAsTenant.current_tenant = nil }

  test "every cuisine has a label in both languages" do
    Takeaway::Restaurant::CUISINE_TYPES.each do |type|
      %i[en nb].each do |locale|
        assert I18n.exists?("takeaway.cuisines.#{type.downcase}", locale), "#{locale} lacks #{type}"
      end
    end
    assert_equal "Norsk", I18n.with_locale(:nb) { @restaurant.cuisine_label }
    assert_equal "Fusion", Takeaway::Restaurant.cuisine_label("Fusion")
  end

  test "a Norwegian reader sees cuisines in Norwegian and filters by the stored key" do
    get "/", params: { locale: "nb" }

    assert_response :success
    assert_select "nav.deal-cats a[href*='cuisine=Norwegian']", text: /Norsk/
    assert_no_match(/>\s*Norwegian\s*</, response.body)
  end
end
