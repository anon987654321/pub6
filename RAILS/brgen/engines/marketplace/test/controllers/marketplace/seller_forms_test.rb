# frozen_string_literal: true

require "test_helper"

# What a seller types and a buyer is shown, where the form and the model had
# drifted apart.
class Marketplace::SellerFormsTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    ActsAsTenant.current_tenant = City.find_by!(domain: "brgen.no")
    @seller = person("forms_seller")
    @buyer = person("forms_buyer")
    @category = Marketplace::Category.create!(name: "Diverse-#{SecureRandom.hex(3)}")
  end

  teardown { ActsAsTenant.current_tenant = nil }

  def person(handle)
    handle = "#{handle}_#{SecureRandom.hex(3)}"
    User.create!(email_address: "#{handle}@brgen.no", password: "password123", username: handle, guest: false)
  end

  def sign_in_as(user)
    host! "brgen.no"
    post session_path, params: { email_address: user.email_address, password: "password123" }
    host! "markedsplass.brgen.no"
  end

  def listing(**attrs)
    Marketplace::Listing.create!(user: @seller, category: @category, title: "Ting #{SecureRandom.hex(3)}",
                                 price_cents: 50_000, status: "active", **attrs)
  end

  test "a job is edited with its own fields and not a price it does not have" do
    job = Marketplace::Listing.create!(user: @seller, category: @category, title: "Kokk", kind: "job", status: "active",
                                       job_detail_attributes: { employer: "Kafeen", salary_min_kroner: "400000" })
    sign_in_as @seller
    get marketplace.edit_listing_path(job)

    assert_response :success
    assert_select "input[name='listing[price_kroner]']", count: 0
    assert_select "input[name='listing[job_detail_attributes][employer]'][value='Kafeen']"

    patch marketplace.listing_path(job), params: { listing: { job_detail_attributes: { salary_min_kroner: "450000" } } }
    detail = Marketplace::JobDetail.where(listing_id: job.id).sole

    assert_equal 45_000_000, detail.salary_min_cents
    assert_equal "Kafeen", detail.employer
  end

  test "a change that says nothing about the shop leaves it on the listing" do
    store = Marketplace::Store.create!(owner: @seller, name: "Boden", slug: "boden-#{SecureRandom.hex(3)}", active: true)
    item = listing(store:)
    sign_in_as @seller
    patch marketplace.listing_path(item), params: { listing: { title: "Nytt navn" } }

    assert_equal [ "Nytt navn", store.id ], Marketplace::Listing.where(id: item.id).pick(:title, :store_id)
  end

  test "a version's price is typed in kroner" do
    item = listing
    sign_in_as @seller
    post marketplace.listing_variants_path(item), params: { variant: { price_kroner: "499,50", stock: 2 } }

    assert_equal 49_950, Marketplace::Variant.find_by!(listing_id: item.id).price_cents
  end

  test "an offer on a listing with versions names one" do
    item = listing
    item.variants.create!(stock: 2)
    sign_in_as @buyer

    assert_no_difference -> { Marketplace::Order.count } do
      post marketplace.listing_orders_path(item), params: { quantity: 1 }
    end
    assert_redirected_to %r{/listings/}
  end

  test "new goods are new in the merchant feed" do
    unused = listing(condition: "new_with_tags")
    worn = listing(condition: "good")
    [ unused, worn ].each do |item|
      item.photos.attach(io: StringIO.new(ActiveSupport::TestCase::PIXEL_PNG), filename: "a.png", content_type: "image/png")
    end
    host! "markedsplass.brgen.no"
    get marketplace.merchant_feed_path
    namespace = { "g" => "http://base.google.com/ns/1.0" }
    feed = Nokogiri::XML(response.body)
    conditions = [ unused, worn ].map { |item| feed.at_xpath("//item[g:id='#{item.id}']/g:condition", namespace)&.text }

    assert_equal %w[new used], conditions
  end

  test "a saved search is named by what it looks for" do
    search = Marketplace::SavedSearch.new(user: @buyer, category: @category)

    assert_equal @category.label, search.title
    assert_equal I18n.t("marketplace.saved_search_everything"), Marketplace::SavedSearch.new(user: @buyer).title
  end

  test "a listing stays on the shop's renewal count after the seller is told" do
    item = listing
    item.update_columns(expires_at: 1.day.from_now, renewal_notice_sent_at: Time.current)

    assert_includes Marketplace::Listing.lapsing, item
    assert_not_includes Marketplace::Listing.expiring_soon, item
  end
end
