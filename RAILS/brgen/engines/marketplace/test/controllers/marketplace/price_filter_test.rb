# frozen_string_literal: true

require "test_helper"

class Marketplace::PriceFilterTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    ActsAsTenant.current_tenant = City.find_by!(domain: "brgen.no")
    seller = User.create!(email_address: "pf_seller@brgen.no", password: "password123", username: "pf_seller")
    category = Marketplace::Category.create!(name: "Pris", slug: "pris-#{SecureRandom.hex(4)}")
    [ 10_000, 50_000, 90_000 ].each do |price_cents|
      Marketplace::Listing.create!(user: seller, category:, title: "Vare #{price_cents}", price_cents:)
    end
    host! "markedsplass.brgen.no"
  end

  teardown { ActsAsTenant.current_tenant = nil }

  test "bounds are kroner, either may be missing, and an unreadable one is none" do
    prices = ->(low, high) { Marketplace::Listing.priced_between(low, high).order(:price_cents).pluck(:price_cents) }

    assert_equal [ 50_000 ], prices.call("100.5", "500")
    assert_equal [ 50_000, 90_000 ], prices.call("500", nil)
    assert_equal [ 10_000 ], prices.call("", "100")
    assert_equal [ 10_000, 50_000, 90_000 ], prices.call("1e999", "-1e999")
  end

  test "a price no listing can have is an empty page, not an error" do
    %w[1e999 -1e999 1e30].each do |price|
      get marketplace.listings_path(min_price: price, max_price: price)
      assert_response :success
      get marketplace.catalog_path(min_price: price, max_price: price)
      assert_response :success
    end
  end
end
