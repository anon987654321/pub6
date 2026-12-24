# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

# amber had AffiliateLink — a URL an owner pastes onto one wardrobe item — and
# no network inventory, so there was nothing to place between posts. These pin
# that the shared band actually renders here, because a partial that is moved
# but never reached is the failure this whole move was for.
class AffiliateFeedUnitTest < ActionDispatch::IntegrationTest
  def seed_products(count, category: "fashion")
    count.times do |i|
      Shared::AffiliateProduct.create!(
        source: "tradedoubler", external_id: "fixture-#{category}-#{i}",
        title: "Linen shirt #{i}", description: "Lightweight linen for everyday wear",
        merchant: "Fjord Studio", image_url: "https://example.test/images/linen-shirt-#{i}.jpg",
        click_url: "https://example.test/p/#{i}",
        category: category, market: "NO", in_stock: true,
        placeholder: false, last_seen_at: Time.current
      )
    end
  end

  def sign_in_as(email)
    user = User.strict_loading(false).create!(email_address: email, password: "password")
    post session_path, params: { email_address: user.email_address, password: "password" }
    user
  end

  # The feed is behind authentication, so seeding signs in as its author.
  def seed_posts(count)
    user = sign_in_as("feed-#{SecureRandom.hex(4)}@example.test")
    count.times { |i| Post.create!(user: user, body: "Outfit #{i}") }
  end

  def test_the_band_renders_between_posts_once_there_is_inventory
    seed_products(4)
    seed_posts(Shared::FeedSlots::CADENCE + 1)

    get feed_posts_url

    assert_response :success
    assert_includes response.body, "affiliate_feed_unit--post"
    assert_select "aside.affiliate_feed_unit--post .affiliate_feed_post_intro", text: I18n.t("affiliate.feed_unit_intro")
    assert_select "aside.affiliate_feed_unit--post .affiliate_feed_post_card"
    assert_select "aside.affiliate_feed_unit--post .affiliate_feed_post_media"
    assert_select "aside.affiliate_feed_unit--post .affiliate_feed_post_header"
    assert_select "aside.affiliate_feed_unit--post .affiliate_feed_post_sponsored", count: 0
    assert_select "aside.affiliate_feed_unit--post .affiliate_feed_post_ad", text: I18n.t("affiliate.ad_label")
    assert_select "aside.affiliate_feed_unit--post details.affiliate_feed_post_menu summary[aria-label]"
    assert_select "aside.affiliate_feed_unit--post .affiliate_feed_post_media img[alt]"
    assert_select "aside.affiliate_feed_unit--post .affiliate_feed_post_copy h2", text: /Linen shirt/
    assert_select "aside.affiliate_feed_unit--post .affiliate_feed_post_menu_panel a[rel='noopener sponsored']", text: I18n.t("affiliate.cta.view_offer")
    assert_select "aside.affiliate_feed_unit--post a.affiliate_feed_post_cta[rel='noopener sponsored']", text: I18n.t("affiliate.cta.view_offer")
    assert_includes response.body, "affiliate_feed_link_disclosure"
    assert_match(/data-outbound-click-epi-value=/, response.body)
    refute_includes response.body, "affiliate_feed_grid"
  end

  # The unit reads the shared locale file. Until the engine loaded every locale
  # rather than social.<locale>.yml literally, affiliate.en.yml sat on disk
  # unread and this rendered translation-missing spans in the app it moved for.
  def test_frontpage_shows_a_fashion_ad_between_its_four_posts
    seed_products(4)
    seed_posts(4)

    get root_path

    assert_response :success
    assert_select "#amber-home-posts-list > li", count: 5
    assert_select "#amber-home-posts-list > li:nth-child(4) aside.affiliate_feed_unit--post", count: 1
    assert_select "#amber-home-posts-list .affiliate_feed_post_ad", text: I18n.t("affiliate.ad_label")
  end

  # Without TradeDoubler approval the tracked catalogue is empty, so the feed
  # falls back to the STUDIO-rendered demo products. They must stay labelled.
  def test_placeholder_catalogue_fills_the_feed_without_tracked_inventory
    Shared::AffiliatePlaceholders.seed!
    seed_posts(Shared::FeedSlots::CADENCE + 1)

    Rails.env.stub(:production?, true) do
      get feed_posts_url
    end

    assert_response :success
    assert_select "aside.affiliate_feed_unit--post .affiliate_feed_post_media img"
    assert_select "aside.affiliate_feed_unit--post .affiliate_feed_placeholder",
                  text: I18n.t("affiliate.placeholder_notice")
  end

  def test_the_bands_strings_resolve_rather_than_reporting_missing
    seed_products(4)
    seed_posts(Shared::FeedSlots::CADENCE + 1)

    get feed_posts_url

    assert_not_includes response.body, "translation missing"
    assert_includes response.body, I18n.t("affiliate.feed_unit_intro")
  end

  # An electronics deal between two outfits reads as a banner; a garment reads
  # as the app working. The category filter is the difference.
  def test_inventory_outside_the_category_is_not_shown
    seed_products(4, category: "electronics")
    seed_posts(Shared::FeedSlots::CADENCE + 1)

    get feed_posts_url

    assert_response :success
    assert_not_includes response.body, "affiliate_feed_unit--post"
    assert_not_includes response.body, "affiliate_feed_grid"
  end

  # A band in the last slot reads as the end of the feed.
  def test_a_feed_shorter_than_the_cadence_gets_no_band
    seed_products(4)
    seed_posts(Shared::FeedSlots::CADENCE)

    get feed_posts_url

    assert_response :success
    assert_not_includes response.body, "affiliate_feed_unit--post"
    assert_not_includes response.body, "affiliate_feed_grid"
  end

  # The old placement counted from the top of each page, so page two restarted
  # the rhythm at its third post. The cadence belongs to the feed, not the page.
  def test_the_band_cadence_continues_across_pages
    seed_products(4)
    seed_posts(30)

    get feed_posts_url(page: 2)

    assert_response :success
    # Page two holds posts 26..30. The unit follows post 27, the second post
    # on this page, so it is the third list item.
    assert_select "ul.feed_list > li:nth-child(3) aside.affiliate_feed_unit--post", count: 1
  end

  # affiliate_honesty reads the partial's source; this reads the page a buyer
  # sees next to the garment's shop links.
  def test_an_item_page_carries_the_affiliate_disclosure_in_its_footer
    user = sign_in_as("disclosure-#{SecureRandom.hex(4)}@example.test")
    item = user.items.create!(title: "Ullkåpe", category: "Outerwear")

    get item_path(item)

    assert_response :success
    assert_select "footer.amber_footer p.affiliate_fine[role=note]", text: /#{Regexp.escape(I18n.t("legal.affiliate_disclosure"))}/
  end

  def test_public_offers_require_approved_host_and_real_fashion_inventory
    previous = ENV.to_h.slice("TRADEDOUBLER_APPROVED_HOSTS", "TRADEDOUBLER_SITE_ID")
    ENV["TRADEDOUBLER_SITE_ID"] = "1"
    host! "amber.nu"
    ENV["TRADEDOUBLER_APPROVED_HOSTS"] = "amber.nu"
    base = { source: "tradedoubler", market: Shared::Tradedoubler.market, in_stock: true,
             placeholder: false, last_seen_at: Time.current, click_url: "https://pdt.tradedoubler.com/click?a(1)" }
    Shared::AffiliateProduct.create!(**base, external_id: "offer-coat", title: "Linen coat")
    Shared::AffiliateProduct.create!(**base, external_id: "offer-laptop", title: "Gaming laptop")
    get partner_offers_path
    assert_response :success
    assert_select ".affiliate_feed_unit--editorial .affiliate_feed_grid", count: 1
    assert_select ".affiliate_feed_tile--text", text: /Linen coat/
    assert_select ".affiliate_feed_tile_action", text: /#{Regexp.escape(I18n.t("affiliate.cta.view_offer"))}/
    assert_select ".affiliate_feed_unit[data-controller=parallax-tilt]", count: 0
    assert_select ".affiliate_feed_tile", text: /Gaming laptop/, count: 0

    ENV["TRADEDOUBLER_APPROVED_HOSTS"] = "brgen.no"
    get partner_offers_path
    assert_response :not_found
  ensure
    %w[TRADEDOUBLER_APPROVED_HOSTS TRADEDOUBLER_SITE_ID].each { |key| ENV[key] = previous[key] }
  end

  def test_no_inventory_renders_no_band_rather_than_an_empty_one
    seed_posts(Shared::FeedSlots::CADENCE + 1)

    get feed_posts_url

    assert_response :success
    assert_not_includes response.body, "affiliate_feed_unit"
  end
end
