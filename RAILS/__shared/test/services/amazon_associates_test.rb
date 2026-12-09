# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

class SharedAmazonAssociatesTest < ActiveSupport::TestCase
  CAMEL = {
    "asin" => "B0CAMEL", "detailPageURL" => "https://www.amazon.se/dp/B0CAMEL?tag=brgen-se-21",
    "itemInfo" => { "title" => { "displayValue" => "Kettle" }, "byLineInfo" => { "brand" => { "displayValue" => "Moccamaster" } } },
    "images" => { "primary" => { "medium" => { "url" => "https://m.media-amazon.com/k.jpg" } } },
    "offersV2" => { "listings" => [ { "price" => { "amount" => 1299.5, "currency" => "SEK" }, "availability" => { "message" => "In Stock" } } ] },
  }.freeze
  PASCAL = {
    "ASIN" => "B0PASCAL",
    "ItemInfo" => { "Title" => { "DisplayValue" => "Lamp" }, "ByLineInfo" => { "Brand" => { "DisplayValue" => "Artek" } } },
    "Images" => { "Primary" => { "Medium" => { "URL" => "https://m.media-amazon.com/l.jpg" } } },
    "Offers" => { "Listings" => [ { "Price" => { "Amount" => 89, "Currency" => "EUR" }, "Availability" => { "Message" => "Currently unavailable." } } ] },
  }.freeze

  setup do
    @env = ENV.to_h.slice("AMAZON_ASSOCIATE_TAG_SE", "AMAZON_ASSOCIATE_TAG_GB", "AMAZON_MARKET")
    ENV["AMAZON_ASSOCIATE_TAG_SE"] = "brgen-se-21"
    ENV.delete("AMAZON_ASSOCIATE_TAG_GB")
    ENV["AMAZON_MARKET"] = "SE"
  end

  teardown do
    %w[AMAZON_ASSOCIATE_TAG_SE AMAZON_ASSOCIATE_TAG_GB AMAZON_MARKET].each { |key| ENV.delete(key) }
    @env.each { |key, value| ENV[key] = value }
  end

  test "an item reads the same in either API casing" do
    camel = parse(CAMEL)
    pascal = parse(PASCAL)

    assert_equal [ "B0CAMEL", "Kettle", "Moccamaster", 129_950, "SEK", true ],
                 camel.values_at(:external_id, :title, :description, :price_cents, :currency, :in_stock)
    assert_equal [ "B0PASCAL", "Lamp", "Artek", 8_900, "EUR", false ],
                 pascal.values_at(:external_id, :title, :description, :price_cents, :currency, :in_stock)
  end

  test "an item without a detail page link is linked through its marketplace with that market's tag" do
    assert_equal "https://www.amazon.se/dp/B0PASCAL?tag=brgen-se-21", parse(PASCAL)[:click_url]
    assert_nil parse({ "asin" => "" })
  end

  test "seeding writes only the products whose market has a tag" do
    written = []
    stub = ->(**row) { written << row }
    Shared::AffiliateProduct.stub(:upsert_from_feed!, stub) do
      count = Shared::AmazonAssociates.seed_asins!([ "b0mug", { asin: "B0GB", market: "GB" }, " " ])

      assert_equal 1, count
    end

    row = written.sole
    assert_equal [ "B0MUG", "Amazon product B0MUG", "Amazon", "brgen-se-21", "SE", true ],
                 row.values_at(:external_id, :title, :merchant, :program_id, :market, :in_stock)
    assert_equal "https://www.amazon.se/dp/B0MUG?tag=brgen-se-21", row[:click_url]
  end

  private

  def parse(item) = Shared::AmazonAssociates.send(:parse_item, item)
end
