# frozen_string_literal: true

module Amber
  # Which garment categories belong to which dressing-room zone.
  #
  # Lives here rather than on OutfitsController because HomeLooks reads FALLBACK
  # too. A controller reaching into another controller for a constant is the
  # shape that produces two copies of it later.
  module DressingRoom
    ZONES = {
      head: [ "Accessories" ],
      top: %w[Tops Outerwear],
      bottom: %w[Bottoms Dresses],
      shoes: [ "Shoes" ],
    }.freeze

    # What a guest sees when no demo wardrobe has been seeded: garment names real
    # enough to show what the feature does, per body region, with a generated
    # photograph shipped in app/assets. HomeLooks builds its looks from these, so
    # no front page waits for a seed.
    FALLBACK = {
      headwear: [
        { title: "Gold hoop earrings", color: "gold", photo: "wardrobe/gold-hoops.webp" },
        { title: "Silk square scarf", color: "rust", photo: "wardrobe/rust-scarf.webp" },
        { title: "Oatmeal ribbed beanie", color: "oatmeal", photo: "wardrobe/oatmeal-beanie.webp" },
        { title: "Cat-eye sunglasses", color: "tortoise", photo: "wardrobe/cateye-sunglasses.webp" },
      ],
      tops: [
        { title: "Oatmeal cashmere crew", color: "oatmeal", photo: "wardrobe/oatmeal-cashmere.webp" },
        { title: "Blush satin blouse", color: "blush", photo: "wardrobe/blush-blouse.webp" },
        { title: "Striped Breton tee", color: "navy/white", photo: "wardrobe/breton-tee.webp" },
        { title: "Navy oversized blazer", color: "navy", photo: "wardrobe/navy-blazer.webp" },
      ],
      bottoms: [
        { title: "Charcoal wide-leg trousers", color: "charcoal", photo: "wardrobe/charcoal-trousers.webp" },
        { title: "Indigo straight-leg jeans", color: "indigo", photo: "wardrobe/indigo-jeans.webp" },
        { title: "Sage pleated midi skirt", color: "sage", photo: "wardrobe/sage-midi-skirt.webp" },
        { title: "Ivory silk slip dress", color: "ivory", photo: "wardrobe/ivory-slip-dress.webp" },
      ],
      shoes: [
        { title: "Black pointed-toe ankle boots", color: "black", photo: "wardrobe/black-ankle-boots.webp" },
        { title: "White leather trainers", color: "white", photo: "wardrobe/white-trainers.webp" },
        { title: "Tan suede loafers", color: "tan", photo: "wardrobe/tan-loafers.webp" },
        { title: "Block-heel pumps", color: "nude", photo: "wardrobe/block-heel-pumps.webp" },
      ],
    }.freeze

    # The category each region stands for, so a fallback garment is drawn as what
    # it is (a scarf is an accessory, not a sweater).
    FALLBACK_CATEGORY = { headwear: "Accessories", tops: "Tops", bottoms: "Bottoms", shoes: "Shoes" }.freeze

    module_function

    # ranker is optional: without one each zone comes back in whatever order
    # the scope gives, which is stable.
    def zones_for(scope, ranker: nil)
      ZONES.transform_values do |categories|
        items = scope.where(category: categories)

        ranker ? ranker.rank(items) : items.to_a
      end
    end
  end
end
