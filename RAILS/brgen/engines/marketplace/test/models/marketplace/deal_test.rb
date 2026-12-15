# frozen_string_literal: true

require "test_helper"

class Marketplace::DealTest < ActiveSupport::TestCase
  test "ends_in is nil without an end" do
    assert_nil Marketplace::Deal.new(headline: "Tilbud").ends_in
  end

  test "ends_in is the remaining seconds while the deal is open" do
    remaining = Marketplace::Deal.new(headline: "Tilbud", ends_at: 2.hours.from_now).ends_in

    assert remaining
    assert_in_delta 2.hours, remaining, 2
  end

  test "ends_in is nil once the deal has ended" do
    assert_nil Marketplace::Deal.new(headline: "Tilbud", ends_at: 1.hour.ago).ends_in
  end

  # A deal is found by its listing's title as well as its own words.
  test "a search finds a live deal by headline, badge or listing title" do
    Brgen::CitySeed.sync! if City.table_exists?
    city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.with_tenant(city) do
      seller = User.strict_loading(false).create!(email_address: "deal_match@brgen.no", password: "password123", city:)
      category = Marketplace::Category.create!(name: "Diverse-#{SecureRandom.hex(3)}")
      listing = Marketplace::Listing.create!(user: seller, title: "Racersykkel", category:,
                                             price_cents: 10_000, status: "active")
      deal = Marketplace::Deal.create!(listing:, headline: "Vårsalg", badge: "100% ekte")

      live = Marketplace::Deal.live.includes(:listing).joins(:listing)
      search = ->(query) { Shared::LiveSearch.call(live, query:, columns: Marketplace::Deal::SEARCH_COLUMNS) }
      assert_equal [ deal.id ], search.call("racer").map(&:id)
      assert_equal [ deal.id ], search.call("vårsalg").map(&:id)
      assert_equal [ deal.id ], search.call("100%").map(&:id)
      assert_empty search.call("0% ekte!").map(&:id), "% in the query is a literal, not a wildcard"
      assert_empty search.call("sofa").map(&:id)
    end
  end

  test "countdown copy resolves in both shipped locales" do
    %i[nb en].each do |locale|
      assert I18n.exists?("marketplace.deals.ends_in", locale: locale), locale
      assert I18n.exists?("marketplace.deals.featured", locale: locale), locale
    end
  end
end
