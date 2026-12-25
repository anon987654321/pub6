# frozen_string_literal: true

require "test_helper"

# The storefront reads and the seller's own write paths: the index with its
# filters, the product page, renew and withdraw. The mutation gate lives in
# ListingPolicy's owner checks and in Shared::TwoFactorAuth, not in a sign-in
# redirect: Shared::Authentication hands every anonymous visitor a soft guest
# Current.user so that no one signs up to list. The guest-listing test pins
# that contract, and the ownership refusals pin where the line is drawn.
class Marketplace::ListingsControllerTest < ActionDispatch::IntegrationTest
  setup do
    # A known apex (DomainRegistry) that is also a marketplace subdomain — the
    # controller 404s "Unknown host" otherwise, and .brgen.no scopes the session.
    host! "markedsplass.brgen.no"
    @seller = User.create!(email_address: "li_seller@example.com", password: "secret1234")
    @buyer = User.create!(email_address: "li_buyer@example.com", password: "secret1234")
    @category = Marketplace::Category.create!(name: "Probe", slug: "li-#{SecureRandom.hex(4)}")
  end

  def sign_in(user)
    post session_path, params: { email_address: user.email_address, password: "secret1234" }
  end

  def listing_for(user, title, price_cents:, store: nil)
    Marketplace::Listing.create!(
      user: user, store: store, category: @category, title: title, price_cents: price_cents
    )
  end

  test "the index renders the city's goods with title and price" do
    listing = listing_for(@seller, "Fjellski 180", price_cents: 45_000)

    get marketplace.listings_path

    assert_response :success
    assert_includes response.body, listing.title
    assert_includes response.body, Shared::MoneyDisplay.format(45_000)
  end

  test "a featured listing without a photo gets a quiet, truthful media state" do
    listing_for(@seller, "Fjellski 180", price_cents: 45_000)

    get marketplace.listings_path

    assert_response :success
    assert_select ".bol_market_hero_media__empty .bol_market_hero_empty",
                  text: I18n.t("marketplace.hero_no_photo")
    refute_match(/<span[^>]*>F<\/span>/, response.body)
  end

  test "a search narrows the grid to what matches" do
    ski = listing_for(@seller, "Freeride ski 180", price_cents: 45_000)
    sofa = listing_for(@seller, "Three-seat sofa", price_cents: 9_000)

    get marketplace.listings_path, params: { q: "ski" }

    assert_response :success
    assert_includes response.body, ski.title
    assert_not_includes response.body, sofa.title
  end

  test "the source filter splits a person's things from a shop's stock" do
    casual = listing_for(@seller, "Upholstered chair", price_cents: 1_200)
    shop = Marketplace::Store.create!(owner: @seller, name: "Stasjonen Sport")
    stocked = listing_for(@seller, "Freeride ski 180", price_cents: 45_000, store: shop)

    get marketplace.listings_path, params: { from: "person", category_id: @category.id }
    assert_response :success
    assert_includes response.body, casual.title
    assert_not_includes response.body, stocked.title

    get marketplace.listings_path, params: { from: "shop", category_id: @category.id }
    assert_response :success
    assert_includes response.body, stocked.title
    assert_not_includes response.body, casual.title
  end

  test "switching seller type keeps the active marketplace filters" do
    params = {
      kind: "goods", q: "ski", from: "person", category_id: @category.id,
      condition: "very_good", min_price: "100", max_price: "500",
      lat: "60.39", lng: "5.32", radius_km: "12", sort: "price_low", page: "4"
    }

    get marketplace.listings_path, params: params
    assert_response :success

    base = params.except(:from, :page)
    assert_select ".listing_filter_group a[href=?]",
                  marketplace.listings_path(base)
    assert_select ".listing_filter_group a[href=?]",
                  marketplace.listings_path(base.merge(from: "person"))
    assert_select ".listing_filter_group a[href=?]",
                  marketplace.listings_path(base.merge(from: "shop"))
  end

  test "switching listing kind keeps search, locality and sort filters" do
    params = {
      kind: "goods", q: "bike", from: "person", category_id: @category.id,
      condition: "good", min_price: "50", max_price: "900",
      lat: "60.39", lng: "5.32", radius_km: "8", sort: "price_low", page: "4"
    }

    get marketplace.listings_path, params: params
    assert_response :success

    Marketplace::Listing::KINDS.each do |kind|
      assert_select "nav.listing_kinds a[href=?]",
                    marketplace.listings_path(params.except(:page).merge(kind: kind))
    end
  end

  test "category shortcuts keep the complete marketplace search context" do
    params = {
      kind: "goods", q: "bike", from: "person", condition: "good",
      min_price: "50", max_price: "900", lat: "60.39", lng: "5.32",
      radius_km: "8", sort: "price_low", page: "4"
    }

    get marketplace.listings_path, params: params
    assert_response :success

    assert_select "nav.deal_cats a[href=?]",
                  marketplace.listings_path(params.except(:page))
    assert_select "nav.deal_cats a[href=?]",
                  marketplace.listings_path(params.except(:page).merge(category_id: @category.id))
  end

  test "the active listing category is identified in the category navigation" do
    get marketplace.listings_path, params: { category_id: @category.id }

    assert_response :success
    assert_select "nav.deal_cats a[aria-current=page][href=?]",
                  marketplace.listings_path(kind: "goods", category_id: @category.id)
  end

  test "the price floor hides what sits below it" do
    cheap = listing_for(@seller, "Paperback shelf", price_cents: 9_000)
    dear = listing_for(@seller, "Freeride ski 180", price_cents: 45_000)

    get marketplace.listings_path, params: { min_price: "100", category_id: @category.id }

    assert_response :success
    assert_includes response.body, dear.title
    assert_not_includes response.body, cheap.title
  end

  test "the product page shows the thing and counts the visit" do
    listing = listing_for(@seller, "Fjellski 180", price_cents: 45_000)

    perform_enqueued_jobs do
      get marketplace.listing_path(listing), headers: { "User-Agent" => "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 Safari/605.1.15" }
    end

    assert_response :success
    assert_includes response.body, listing.title
    assert_equal 1, listing.reload.views_count
    assert Marketplace::ListingEvent.where(listing_id: listing.id, event_type: "click").exists?
  end

  test "a prefetch and a crawler read the product page without counting a visit" do
    listing = listing_for(@seller, "Fjellski 180", price_cents: 45_000)

    get marketplace.listing_path(listing), headers: { "Sec-Purpose" => "prefetch" }
    get marketplace.listing_path(listing), headers: { "User-Agent" => "Googlebot/2.1 (+http://www.google.com/bot.html)" }

    assert_response :success
    assert_equal 0, listing.reload.views_count
    assert_not Marketplace::ListingEvent.where(listing_id: listing.id, event_type: "click").exists?
  end

  test "a signed-in buyer sees the offer form on the listing page" do
    listing = listing_for(@seller, "Fjellski 180", price_cents: 45_000)
    sign_in(@buyer)

    get marketplace.listing_path(listing)

    assert_response :success
    assert_includes response.body, "order[message]"
  end

  test "saving a listing without choosing a photo keeps its photos, and a new one joins them" do
    listing = listing_for(@seller, "Sykkel med bilder", price_cents: 100_00)
    png = Base64.decode64("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")
    2.times { |n| listing.photos.attach(io: StringIO.new(png), filename: "s#{n}.png", content_type: "image/png") }
    sign_in(@seller)

    get marketplace.edit_listing_path(listing)
    assert_select "input[name='listing[remove_photo_ids][]']", 2

    patch marketplace.listing_path(listing), params: { listing: { title: "Sykkel", photos: [ "" ] } }
    assert_equal 2, Marketplace::Listing.find(listing.id).photos.count

    added = Rack::Test::UploadedFile.new(StringIO.new(png), "image/png", original_filename: "ny.png")
    patch marketplace.listing_path(listing.reload), params: { listing: { photos: [ added ] } }
    assert_equal 3, Marketplace::Listing.find(listing.id).photos.count
  end

  test "an old numeric link answers with a permanent redirect to the slug" do
    listing = listing_for(@seller, "Fjellski 180", price_cents: 45_000)

    get marketplace.listing_path(listing.id)

    assert_response :moved_permanently
    assert_redirected_to marketplace.listing_path(listing)
  end

  # ListingPolicy::Scope reads `live`, so a listing whose window lapsed leaves
  # the index while its row stays active; show? refuses it to everyone but the
  # owner, who keeps the way back in to renew.
  test "a lapsed listing leaves the index and refuses the page" do
    listing = listing_for(@seller, "Gone ski", price_cents: 45_000)
    listing.update_columns(expires_at: 1.hour.ago)

    get marketplace.listings_path

    assert_response :success
    assert_not_includes response.body, listing.title

    get marketplace.listing_path(listing)
    assert_redirected_to marketplace.root_path
    assert_equal I18n.t("shared.flash.not_authorized"), flash[:alert]
  end

  test "the owner renews a lapsed listing and the window restarts" do
    listing = listing_for(@seller, "Gone ski", price_cents: 45_000)
    listing.update_columns(expires_at: 1.hour.ago)
    sign_in(@seller)

    get marketplace.listing_path(listing)
    assert_response :success

    post marketplace.renew_listing_path(listing)
    assert_redirected_to marketplace.listing_path(listing)
    assert_equal I18n.t("flash.marketplace.listing_renewed"), flash[:notice]
    assert_not listing.reload.expired?
    assert listing.reload.expires_at > 44.days.from_now
  end

  test "a non-owner cannot edit or withdraw a listing that is not theirs" do
    listing = listing_for(@seller, "Fjellski 180", price_cents: 45_000)
    sign_in(@buyer)

    patch marketplace.listing_path(listing), params: { listing: { title: "Hijacked" } }
    assert_redirected_to marketplace.root_path
    assert_equal I18n.t("shared.flash.not_authorized"), flash[:alert]
    assert_equal "Fjellski 180", listing.reload.title

    delete marketplace.listing_path(listing)
    assert_redirected_to marketplace.root_path
    assert_equal "active", listing.reload.status
  end

  # Destroy withdraws rather than deletes: the orders against the listing are a
  # financial record, so the row keeps its place with status removed.
  test "the owner withdraws a listing and the public loses it" do
    listing = listing_for(@seller, "Fjellski 180", price_cents: 45_000)
    sign_in(@seller)

    delete marketplace.listing_path(listing)

    assert_redirected_to marketplace.listings_path
    assert_equal "removed", listing.reload.status
  end

  test "a signed-in seller publishes a goods listing" do
    sign_in(@seller)

    assert_difference -> { Marketplace::Listing.count }, 1 do
      post marketplace.listings_path, params: {
        listing: { title: "Sykkelhjelm", kind: "goods", price_cents: 34_900, category_id: @category.id },
      }
    end

    assert_redirected_to %r{/listings/}
    assert_equal I18n.t("flash.marketplace.listing_published"), flash[:notice]
    listing = Marketplace::Listing.order(:id).last
    assert_equal "Sykkelhjelm", listing.title
    assert_equal 34_900, listing.price_cents
    assert_equal @seller.id, listing.user_id
    assert_equal "active", listing.status
    assert_nil listing.store_id
  end

  # The refusal re-renders :new with @kind, @categories and @stores set — the
  # form reads all three, and a create that skipped them 500'd instead of
  # showing the reader what was wrong.
  test "a refused listing answers with its form" do
    sign_in(@seller)

    assert_no_difference -> { Marketplace::Listing.count } do
      post marketplace.listings_path, params: {
        listing: { title: "", kind: "goods", price_cents: 34_900, category_id: @category.id },
      }
    end

    assert_response :unprocessable_entity
    assert_select "form[action*='/listings']"
  end

  # The Craigslist access model: ListingPolicy asks only for a user, and the
  # authentication concern gives every anonymous visitor a soft guest account.
  test "an anonymous visitor lists without signing up" do
    assert_difference -> { Marketplace::Listing.count }, 1 do
      post marketplace.listings_path, params: {
        listing: { title: "Stol fra en gjest", kind: "goods", price_cents: 1_500, category_id: @category.id },
      }
    end

    assert_redirected_to %r{/listings/}
    listing = Marketplace::Listing.order(:id).last
    assert User.exists?(id: listing.user_id, guest: true)
  end

  # Reporting reached posts and messages only, so a scam listing, a review or
  # a question could not be reported from the page that shows it.
  test "a signed-in reader can report the listing, its reviews and its questions" do
    listing = listing_for(@seller, "Mistenkelig sykkel", price_cents: 1_000)
    reviewer = User.create!(email_address: "li_reviewer@example.com", password: "secret1234")
    # Past the purchase rule: the review's existence is the subject, not how it got there.
    review = Marketplace::Review.new(listing:, user: reviewer, rating: 5, body: "Strålende")
    review.save!(validate: false)
    question = Marketplace::Question.create!(listing:, user: @seller, body: "Ring meg?")
    sign_in(@buyer)

    get marketplace.listing_path(listing)

    assert_response :success
    [ listing, review, question ].each do |target|
      assert_select "#report_#{ActionView::RecordIdentifier.dom_id(target)} form[action=?]", main_app.reports_path
    end
  end

  # A private sale and a rental are where advance-payment scams live; the buy
  # box says how to pay safely, and a home adds the deposit rule, as does the
  # housing form beside its deposit field.
  test "a private listing warns how to pay and a housing listing warns about the deposit" do
    goods = listing_for(@seller, "Brukt sofa", price_cents: 2_000)
    home = listing_for(@seller, "Hybel på Møhlenpris", price_cents: 900_000)
    home.update_columns(kind: "housing")
    sign_in(@buyer)

    get marketplace.listing_path(goods)
    assert_includes response.body, I18n.t("marketplace.private_seller_safety")

    get marketplace.listing_path(home)
    assert_includes response.body, I18n.t("marketplace.housing_deposit_warning")

    get marketplace.new_listing_path(kind: "housing")
    assert_select "#housing_deposit_help", text: I18n.t("marketplace.housing_deposit_warning")
  end
end
