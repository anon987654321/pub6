# frozen_string_literal: true

module Shared
  # Demo catalogue for the affiliate feed while TradeDoubler approval is
  # pending. Rows are always placeholder: true, so .real never counts them as
  # payable inventory.
  #
  # The images are STUDIO's cut-out product renders from
  # STUDIO/photo/selfie/demo_wardrobe.rb, copied into the shared asset path so both
  # brgen and amber can render them without a live feed.
  module AffiliatePlaceholders
    SOURCE = "tradedoubler"

    PRODUCTS = [
      { external_id: "ph-studio-wrap-coat", title: "Camel wool wrap coat",
        merchant: "Zalando", price_cents: 2_499_00, currency: "NOK",
        category: "fashion", url: "https://www.zalando.no/",
        image: "affiliate/camel-wrap-coat.webp",
        description: "Kamelull, kneelangt snitt og mykt belte." },
      { external_id: "ph-studio-cashmere", title: "Oatmeal cashmere crew neck",
        merchant: "Boozt", price_cents: 1_799_00, currency: "NOK",
        category: "fashion", url: "https://www.boozt.com/no/no",
        image: "affiliate/oatmeal-cashmere.webp",
        description: "Myk kashmir, rund hals og avslappet passform." },
      { external_id: "ph-studio-blazer", title: "Navy oversized linen blazer",
        merchant: "Zalando", price_cents: 1_499_00, currency: "NOK",
        category: "fashion", url: "https://www.zalando.no/",
        image: "affiliate/navy-blazer.webp",
        description: "Oversized linblazer med enkeltsnitt." },
      { external_id: "ph-studio-ankle-boots", title: "Black leather ankle boots",
        merchant: "Nelly", price_cents: 1_299_00, currency: "NOK",
        category: "fashion", url: "https://nelly.com/no/",
        image: "affiliate/black-ankle-boots.webp",
        description: "Spiss tå og lav blokkhel." },
      { external_id: "ph-studio-crossbody", title: "Tan leather crossbody bag",
        merchant: "Zalando", price_cents: 899_00, currency: "NOK",
        category: "fashion", url: "https://www.zalando.no/",
        image: "affiliate/tan-crossbody.webp",
        description: "Liten strukturert skinnveske med skulderrem." },
      { external_id: "ph-studio-sunglasses", title: "Tortoiseshell cat-eye sunglasses",
        merchant: "Boozt", price_cents: 499_00, currency: "NOK",
        category: "fashion", url: "https://www.boozt.com/no/no",
        image: "affiliate/cateye-sunglasses.webp",
        description: "Klassisk kattøyemodell i skilpaddemønster." },
      { external_id: "ph-studio-hoops", title: "Gold hoop earrings",
        merchant: "Nelly", price_cents: 349_00, currency: "NOK",
        category: "fashion", url: "https://nelly.com/no/",
        image: "affiliate/gold-hoops.webp",
        description: "Polerte gullfargede ringer." },
      { external_id: "ph-studio-trainers", title: "White leather trainers",
        merchant: "Zalando", price_cents: 1_199_00, currency: "NOK",
        category: "fashion", url: "https://www.zalando.no/",
        image: "affiliate/white-trainers.webp",
        description: "Lave hvite skinnsneakers uten logo." },
      { external_id: "ph-studio-slip-dress", title: "Ivory silk slip dress",
        merchant: "Boozt", price_cents: 1_599_00, currency: "NOK",
        category: "fashion", url: "https://www.boozt.com/no/no",
        image: "affiliate/ivory-slip-dress.webp",
        description: "Midi-length slipkjole i elfenbenssilke." },
    ].freeze

    module_function

    def seed!(market: "NO")
      return 0 unless Shared::AffiliateProduct.table_exists?

      PRODUCTS.count do |row|
        Shared::AffiliateProduct.upsert_from_feed!(
          source: SOURCE,
          external_id: row[:external_id],
          title: row[:title],
          description: row[:description],
          merchant: row[:merchant],
          price_cents: row[:price_cents],
          currency: row[:currency],
          image_url: row[:image],
          click_url: row[:url],
          category: row[:category],
          market:,
          in_stock: true,
          placeholder: true
        )
        true
      end
    end
  end
end
