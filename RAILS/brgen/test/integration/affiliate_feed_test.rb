# frozen_string_literal: true

require "test_helper"

# The front page is the surface an operator sees first. This pins the data path
# from a persisted TradeDoubler product through the shared feed slot into the
# Brgen post feed, not just that a band exists.
class AffiliateFeedTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    @author = User.strict_loading(false).create!(
      email_address: "affiliate-feed-#{SecureRandom.hex(4)}@brgen.no",
      password: "password12345", city: @city
    )
    Shared::AffiliateProduct.where(source: "tradedoubler").delete_all
    Shared::AffiliateProduct.create!(
      source: "tradedoubler", external_id: "feed-raincoat", title: "Regnjakke fra XXL",
      description: "Skalljakke for Bergen", merchant: "XXL",
      image_url: "https://example.test/raincoat.jpg",
      click_url: "https://example.test/click/raincoat",
      category: "fashion", market: "NO", in_stock: true, placeholder: false,
      last_seen_at: Time.current
    )
  end

  teardown { ActsAsTenant.current_tenant = nil }

  test "a TradeDoubler product fills the band until it expires and is refreshed" do
    ActsAsTenant.with_tenant(@city) do
      4.times { |n| Post.create!(user: @author, city: @city, title: "Innlegg #{n}", content: "Tekst #{n}") }
    end

    host! "brgen.no"
    get root_path

    assert_response :success
    locale = css_select("html").first["lang"]
    assert_select "#home-feed > li:nth-child(3) aside.affiliate_feed_unit--post" do
      assert_select "p.affiliate_feed_label", text: I18n.t("affiliate.sponsored", locale:)
      assert_select ".affiliate_feed_post_copy h2", text: /Regnjakke fra XXL/
      assert_select "a.affiliate_feed_post_cta[rel='noopener sponsored']"
    end

    travel Shared::AffiliateProduct::STALE_AFTER + 1.minute do
      get root_path
      assert_response :success
      assert_select ".affiliate_feed_post_copy h2", text: /Regnjakke fra XXL/, count: 0

      Shared::AffiliateProduct.upsert_from_feed!(source: "tradedoubler", external_id: "feed-raincoat")
      get root_path
      assert_response :success
      assert_select ".affiliate_feed_post_copy h2", text: /Regnjakke fra XXL/, count: 1
    end
  end
end
