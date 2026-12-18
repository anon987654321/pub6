# frozen_string_literal: true

require "test_helper"

# Deals are public and searchable by what they sell; delivery addresses are the
# buyer's own and nobody else's.
class MarketplaceDealsAndAddressesTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists? && !City.exists?(domain: "brgen.no")
    @city = City.find_by!(domain: "brgen.no")
    @seller = create_user("md_seller")
    @buyer = create_user("md_buyer")
    @other = create_user("md_other")
    ActsAsTenant.current_tenant = @city
    category = Marketplace::Category.create!(name: "Møbler", slug: "mobler-#{SecureRandom.hex(4)}")
    @listing = Marketplace::Listing.create!(user: @seller, category: category,
                                            title: "Teakbord #{SecureRandom.hex(2)}", price_cents: 90_000)
    @deal = Marketplace::Deal.create!(listing: @listing, headline: "Halv pris i helgen", discount_percent: 50)
  end

  teardown { ActsAsTenant.current_tenant = nil }

  def create_user(name)
    User.strict_loading(false).create!(
      email_address: "#{name}@brgen.no", password: "password123", username: name, guest: false
    )
  end

  def sign_in_as(user)
    host! "brgen.no"
    post session_path, params: { email_address: user.email_address, password: "password123" }
    host! "markedsplass.brgen.no"
  end

  test "a guest sees the deals and one deal" do
    host! "markedsplass.brgen.no"

    get marketplace.deals_path
    assert_response :success
    assert_includes response.body, @deal.headline

    get marketplace.deal_path(@deal)
    assert_response :success
    assert_includes response.body, @listing.title
  end

# The sale red is gated: a deal's discount wears it, a sold listing does not.
test "only a deal badge wears the sale red" do
  host! "markedsplass.brgen.no"

  get marketplace.deals_path
  assert_select ".deal_badge.deal_badge__sale", text: I18n.t("marketplace.percent_off", percent: 50)

  @listing.update!(status: "sold")
  get marketplace.listings_path
  assert_select ".deal_badge__sale", count: 0
end

  test "a deal is found by its headline or by the title of what it sells" do
    host! "markedsplass.brgen.no"

    get marketplace.deals_path(q: "Halv pris")
    assert_includes response.body, @deal.headline

    get marketplace.deals_path(q: "Teakbord")
    assert_includes response.body, @deal.headline
    result = controller.instance_variable_get(:@live_search_result)
    assert result, "deals search goes through Shared::LiveSearch, so it is counted like every vertical"
    assert_equal 1, result.result_count

    get marketplace.deals_path(q: "Sofa")
    assert_not_includes response.body, @deal.headline
  end

  test "affiliate deals use only fresh tracked inventory on approved hosts" do
    previous = ENV.to_h.slice("TRADEDOUBLER_APPROVED_HOSTS", "TRADEDOUBLER_SITE_ID")
    ENV["TRADEDOUBLER_SITE_ID"] = "1"
    ENV["TRADEDOUBLER_APPROVED_HOSTS"] = "markedsplass.brgen.no"
    host! "markedsplass.brgen.no"
    base = { source: "tradedoubler", market: Shared::Tradedoubler.market, in_stock: true,
             placeholder: false, last_seen_at: Time.current, click_url: "https://pdt.tradedoubler.com/click?a(1)" }
    Shared::AffiliateProduct.create!(**base, external_id: "partner-fresh", title: "Partner fresh offer")
    7.times do |index|
      Shared::AffiliateProduct.create!(**base, external_id: "partner-grid-#{index}", title: "Partner grid offer #{index}")
    end
    Shared::AffiliateProduct.create!(**base.merge(placeholder: true), external_id: "partner-example", title: "Partner example offer")
    Shared::AffiliateProduct.create!(**base.merge(last_seen_at: 3.days.ago), external_id: "partner-stale", title: "Partner stale offer")
    Shared::AffiliateProduct.create!(**base.merge(click_url: "https://nottradedoubler.com/click"), external_id: "partner-fake", title: "Partner fake offer")

    Shared::AffiliateProduct.create!(**base.merge(click_url: "https://pdt.tradedoubler.com/click?a(999)"), external_id: "partner-wrong-site", title: "Partner wrong site offer")

    Shared::AffiliateProduct.create!(**base, external_id: "wolt-only", title: "Wolt food referral", program_id: "332863")
    get marketplace.deals_path
    assert_response :success
    assert_select ".affiliate_feed_tile", text: /Wolt food referral/, count: 0
    assert_select ".affiliate_feed_tile", text: /Partner fresh offer/
    assert_select ".affiliate_feed_unit--brgen.affiliate_feed_unit--collage", minimum: 1
    assert_select "#partner-selection .affiliate_feed_tile", text: /Partner grid offer/, count: 7
    assert_select ".affiliate_gallery_intro .affiliate_gallery_wordmark"
    assert_select ".affiliate_gallery_enter[href='#partner-selection']"
    assert_select "#partner-selection.affiliate_feed_grid[tabindex='0']", count: 1
    assert_select ".affiliate_feed_tile", text: /Partner (example|stale|fake|wrong site) offer/, count: 0

    get marketplace.root_path
    assert_response :success
    assert_select "#marketplace-partner-selection .affiliate_feed_tile", text: /Partner fresh offer/
    assert_select ".affiliate_feed_tile", text: /Partner (example|stale|fake|wrong site) offer/, count: 0

    get marketplace.listings_path(kind: "job")
    assert_select "#marketplace-partner-selection", count: 0

    get marketplace.listings_path(q: "unrelated")
    assert_select "#marketplace-partner-selection", count: 0

    ENV["TRADEDOUBLER_APPROVED_HOSTS"] = "brgen.no"
    get marketplace.deals_path
    assert_select ".affiliate_feed_tile", count: 0
  ensure
    %w[TRADEDOUBLER_APPROVED_HOSTS TRADEDOUBLER_SITE_ID].each { |key| ENV[key] = previous[key] }
  end

  def address_params(recipient)
    # marketplace_address: the key the address page's form posts.
    { marketplace_address: { recipient:, line1: "Torget 1", postcode: "5003",
                             city_name: "Bergen", country_code: "NO" } }
  end

  test "the first address saved becomes the default" do
    sign_in_as(@buyer)

    post marketplace.addresses_path, params: address_params("Kari")
    post marketplace.addresses_path, params: address_params("Ola")

    addresses = Marketplace::Address.where(user_id: @buyer.id).order(:id)
    assert_equal [ true, false ], addresses.map(&:default_address)
  end

  test "an address is the buyer's own to change or remove" do
    address = Marketplace::Address.create!(user: @buyer, recipient: "Kari", line1: "Torget 1",
                                           postcode: "5003", city_name: "Bergen", country_code: "NO")
    sign_in_as(@other)

    delete marketplace.address_path(address)
    assert_response :not_found
    assert Marketplace::Address.exists?(address.id)

    sign_in_as(@buyer)
    delete marketplace.address_path(address)
    assert_not Marketplace::Address.exists?(address.id)
  end
end
