# frozen_string_literal: true

require "test_helper"

class MarketplaceComparisonTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists? && !City.exists?(domain: "brgen.no")
    @bergen = City.find_by!(domain: "brgen.no")
    @oslo = City.find_or_create_by!(domain: "oshlo.no") do |city|
      city.assign_attributes(name: "Oslo", slug: "oslo-comparison", country_code: "NO", locale: "nb", currency: "NOK")
    end
    ActsAsTenant.current_tenant = @bergen
    @category = Marketplace::Category.create!(name: "Sykler", slug: "sykler-#{SecureRandom.hex(3)}")
    @seller = user("compare-bergen")
    @first = listing("Lastesykkel", 22_000_00, "very_good")
    @second = listing("Bysykkel", 8_500_00, "good")
  end

  teardown { ActsAsTenant.current_tenant = nil }

  test "compares decision attributes for public listings" do
    host! "markedsplass.brgen.no"
    get marketplace.compare_listings_path(ids: [ @first.to_param, @second.to_param ])

    assert_response :success
    assert_select "table.marketplace_compare" do
      assert_select "th[scope=col]", text: @first.title
      assert_select "th[scope=col]", text: @second.title
      assert_select "th[scope=row]", text: I18n.t("marketplace.filter_condition")
      assert_select "td", text: @first.condition_label
      assert_select "td", text: @second.price_display
    end
  end

  test "excludes another city even when its id is requested" do
    ActsAsTenant.current_tenant = @oslo
    oslo_category = Marketplace::Category.create!(name: "Sykler", slug: "oslo-sykler-#{SecureRandom.hex(3)}")
    oslo_listing = Marketplace::Listing.create!(
      user: user("compare-oslo"), category: oslo_category, title: "Oslo-hemmelighet",
      description: "Skal aldri vises i Bergen.", price_cents: 4_000_00,
      condition: "good", location: "Oslo"
    )
    ActsAsTenant.current_tenant = @bergen
    host! "markedsplass.brgen.no"

    get marketplace.compare_listings_path(ids: [ @first.to_param, @second.to_param, oslo_listing.id ])

    assert_response :success
    assert_includes response.body, @first.title
    assert_includes response.body, @second.title
    assert_not_includes response.body, oslo_listing.title
  end

  test "a listing slug and numeric id count as one candidate" do
    host! "markedsplass.brgen.no"

    get marketplace.compare_listings_path(ids: [ @first.to_param, @first.id, @second.to_param ])
    assert_response :success
    assert_select "table.marketplace_compare th[scope=col]", text: @first.title, count: 1
    assert_select "table.marketplace_compare th[scope=col]", text: @second.title, count: 1

    get marketplace.compare_listings_path(ids: [ @first.to_param, @first.id ])
    assert_redirected_to marketplace.listings_path
  end

  test "refuses a single or incompatible candidate" do
    other_category = Marketplace::Category.create!(name: "Møbler", slug: "mobler-#{SecureRandom.hex(3)}")
    incompatible = Marketplace::Listing.create!(
      user: @seller, category: other_category, title: "Bord", description: "Massivt bord.",
      price_cents: 2_000_00, condition: "good", location: "Bergen"
    )
    host! "markedsplass.brgen.no"

    get marketplace.compare_listings_path(ids: [ @first.to_param, incompatible.to_param ])

    assert_redirected_to marketplace.listings_path
    assert_equal I18n.t("marketplace.compare_needs_two"), flash[:alert]
  end

  private

  def user(prefix)
    User.strict_loading(false).create!(
      email_address: "#{prefix}-#{SecureRandom.hex(3)}@example.test",
      username: "#{prefix}-#{SecureRandom.hex(2)}", password: "password123", guest: false
    )
  end

  def listing(title, price, condition)
    Marketplace::Listing.create!(
      user: @seller, category: @category, title:, description: "Pent brukt og kontrollert.",
      price_cents: price, condition:, location: "Bergen"
    )
  end
end
