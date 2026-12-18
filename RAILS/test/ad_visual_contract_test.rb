# frozen_string_literal: true

require "minitest/autorun"
require "erb"
require "yaml"

# The RAILS side of the ad visual contract: every shared ad partial must be
# buildable only through the token contract MASTER/data/tokens.yml names, and
# every advertising surface must carry its disclosure. MASTER audits rendered
# ads with tools/visual/audit_ad.rb; this test binds the source partials to
# that same contract, so an ad that passes the audit cannot be assembled from
# a partial the contract would reject.
#
# The two surfaces carry their disclosure differently and both ways are
# contractual: _ad_slot (AdSense) is consent-gated and labelled through
# t("shared.advertisement"); _affiliate_feed_unit (Tradedoubler/Amazon)
# renders the affiliate_disclosure partial and a per-link paid-link mark.
class AdVisualContractTest < Minitest::Test
  SHARED = File.expand_path("../__shared/app/views/shared", __dir__)
  TOKENS = YAML.safe_load(
    File.read(File.expand_path("../../MASTER/data/tokens.yml", __dir__), encoding: "UTF-8"),
    aliases: true
  )

  def test_shared_ad_partials_exist
    %w[_ad_slot.html.erb _affiliate_feed_unit.html.erb _affiliate_disclosure.html.erb].each do |partial|
      assert File.file?(File.join(SHARED, partial)), "missing shared ad partial #{partial}"
    end
  end

  def test_affiliate_unit_names_the_contract_family_and_carries_the_disclosure
    text = read("_affiliate_feed_unit.html.erb")
    assert text.include?("affiliate_feed_unit"), "the unit must keep its contract class family"
    assert text.include?("shared/affiliate_disclosure"),
           "the affiliate unit must render the disclosure partial"
    assert text.include?("rel=\"noopener sponsored\""),
           "outbound affiliate links must be marked sponsored"
  end

  def test_affiliate_unit_marks_each_paid_link
    text = read("_affiliate_feed_unit.html.erb")
    assert text.include?("affiliate_feed_link_disclosure"),
           "each affiliate link carries its own paid-link disclosure"
  end

  def test_post_feed_variant_uses_native_sponsored_post_anatomy
    text = read("_affiliate_feed_unit.html.erb")
    %w[
      affiliate_feed_unit--post affiliate_feed_post_intro affiliate_feed_post_card
      affiliate_feed_post_header affiliate_feed_post_avatar affiliate_feed_post_ad
      affiliate_feed_post_menu affiliate_feed_post_media affiliate_feed_post_copy
    ].each do |class_name|
      assert_includes text, class_name
    end
    refute_includes text, "affiliate_feed_post_sponsored"
    assert_includes text, 't("affiliate.feed_unit_intro")'
    assert_includes text, 't("affiliate.sponsored")'
    assert_includes text, 't("affiliate.ad_label")'
    assert_includes text, 't("affiliate.more_options")'
    assert_includes text, 't("affiliate.cta.view_offer")'
    assert_includes text, 'class: "affiliate_feed_post_cta"'
    assert_includes text, "deal.price.present?"
    assert_includes text, "affiliate_product_content_allowed?(deal)"
    assert_includes text, 'render "shared/affiliate_disclosure"'
    assert_includes text, 'rel: "noopener sponsored"'
  end

  def test_catalogue_links_have_an_action_and_missing_images_have_no_empty_post_panel
    text = read("_affiliate_feed_unit.html.erb")
    assert_includes text, "affiliate_feed_tile_action"
    assert_includes text, "affiliate_feed_post_card--text"
    refute_includes text, "affiliate_feed_post_media__empty"
    # Default Brgen surfaces collage; an explicit post layout does not.
    assert_includes text, 'collage = requested_layout == "collage" || (requested_layout.blank? && brgen_surface && !post_feed)'
    voucher = read("_affiliate_vouchers.html.erb")
    assert_includes voucher, "affiliate_voucher_list"
    assert_includes voucher, "affiliate_voucher_link"
    assert_includes voucher, 'rel: "noopener sponsored"'
  end

  def test_ad_slot_is_consent_gated_and_labelled
    text = read("_ad_slot.html.erb")
    assert text.include?("advertising_consent?"),
           "_ad_slot must render nothing without an advertising-consent signal"
    assert text.include?("ad_slot_label"),
           "_ad_slot must label the surface as an advertisement"
  end

  def test_brgen_gallery_class_stays_with_brgen_surface
    text = read("_affiliate_feed_unit.html.erb")
    assert_includes text, '("affiliate_feed_unit--brgen" if brgen_surface && collage)'
    assert_includes text, '("affiliate_feed_unit--collage" if collage)'
  end

  def test_ad_partials_carry_no_hard_coded_hex_colors
    %w[_ad_slot.html.erb _affiliate_feed_unit.html.erb _affiliate_disclosure.html.erb].each do |partial|
      hexes = read(partial).scan(/#[0-9a-fA-F]{3,8}\b/)
      assert_empty hexes, "#{partial} hard-codes colors #{hexes.uniq}; every color resolves through a token"
    end
  end

  def test_disclosure_partial_says_what_the_contract_requires
    assert read("_affiliate_disclosure.html.erb").match?(/affiliate|sponsor|advertis/i),
           "the disclosure must name the relationship: affiliate, sponsored or advertising"
  end

  def test_tradedoubler_service_and_conversion_model_survive_the_contract
    %w[app/services/shared/tradedoubler.rb app/models/shared/affiliate_product.rb].each do |path|
      full = File.expand_path("../__shared/#{path}", __dir__)
      assert File.file?(full), "the monetisation stack lost #{path}; the ad contract depends on it"
    end
  end

  private

  def read(partial)
    File.read(File.join(SHARED, partial), encoding: "UTF-8")
  end
end

class SponsoredPostLayoutTest < Minitest::Test
  def test_in_feed_sponsored_card_uses_a_horizontal_media_and_copy_layout
    css = File.read(File.expand_path("../__shared/app/assets/stylesheets/_affiliate_feed_unit.scss", __dir__))
    post = css.split(".affiliate_feed_post_card {", 2).last.split("\n}", 2).first
    wrapper = css.split(".affiliate_feed_unit--post {", 2).last.split("\n}", 2).first

    assert_includes wrapper, "display: block"
    assert_includes post, "display: grid"
    assert_includes post, "grid-template-columns: minmax(88px, 31%)"
    assert_includes post, "aspect-ratio: auto"
    assert_includes post, "border-radius:"
    assert_includes css, "grid-template-columns: minmax(136px, 27%)"
    refute_includes css, "aspect-ratio: 3.65 / 1"
    assert_includes css, ".affiliate_feed_post_cta"
    assert_includes css, ".affiliate_feed_post_intro"
    assert_includes css, "color-mix(in srgb, var(--cinema-backdrop)"
    assert_includes css, ".affiliate_feed_post_media img"
    assert_includes css, "object-fit: contain"
    assert_includes css, "@media (min-width: 480px)"
  end
end
