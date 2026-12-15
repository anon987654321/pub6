# frozen_string_literal: true

require "test_helper"

# Saved searches: an invalid search is refused with a message rather than a
# 500 from create!, alerts switch on and off from the list, and the run link
# carries the saved place, which the listings grid now narrows to.
class Marketplace::SavedSearchesControllerTest < ActionDispatch::IntegrationTest
  setup do
    host! "markedsplass.brgen.no"
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    @buyer = User.create!(email_address: "ss_buyer_#{SecureRandom.hex(3)}@example.com", password: "secret1234")
  end

  def sign_in
    post session_path, params: { email_address: @buyer.email_address, password: "secret1234" }
  end

  test "an invalid search is refused with a message" do
    sign_in

    assert_no_difference -> { Marketplace::SavedSearch.count } do
      post marketplace.saved_searches_path, params: { saved_search: { name: "x" * 200, query: "sykkel" } }
    end
    assert_response :redirect
    assert flash[:alert].present?
  end

  test "alerts switch on and off from the saved list" do
    sign_in
    search = @buyer.marketplace_saved_searches.create!(query: "sykkel", notify: false)

    patch marketplace.saved_search_path(search), params: { notify: true }
    assert search.reload.notify?
    assert_equal @city.id, search.city_id
    assert_equal I18n.t("flash.marketplace.alerts_on"), flash[:notice]

    patch marketplace.saved_search_path(search), params: { notify: false }
    refute search.reload.notify?
  end

  test "the list offers the toggle and runs the search in its place" do
    sign_in
    search = @buyer.marketplace_saved_searches.create!(query: "sykkel", location: "Sandviken", notify: true, city: @city)

    get marketplace.saved_searches_path

    page = Nokogiri::HTML(response.body)
    toggle = page.at_css("form[action='#{marketplace.saved_search_path(search)}'] button[aria-pressed]")
    assert_equal "true", toggle["aria-pressed"]
    assert_equal I18n.t("marketplace.alerts_turn_off"), toggle.text.strip
    run = page.css("a").find { _1.text.strip == I18n.t("marketplace.run_search") }
    assert_includes run["href"], "location=Sandviken"
  end

  test "the listings grid narrows to the saved place" do
    seller = User.create!(email_address: "ss_seller_#{SecureRandom.hex(3)}@example.com", password: "secret1234")
    category = Marketplace::Category.create!(name: "Probe", slug: "ss-#{SecureRandom.hex(4)}")
    # The grid shows the request city's listings, and a listing takes its city from the tenant.
    here, there = ActsAsTenant.with_tenant(@city) do
      %w[Sandviken Fana].map do |place|
        Marketplace::Listing.create!(user: seller, category:, title: "Sykkel #{place}", price_cents: 100, stock: 1,
                                     location: place)
      end
    end

    get marketplace.listings_path(location: "Sandviken")

    grid = Nokogiri::HTML(response.body).at_css("div.deal_grid#marketplace-listings-grid").text
    assert_includes grid, here.title
    refute_includes grid, there.title
  end
end
