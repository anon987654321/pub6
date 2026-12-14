# frozen_string_literal: true

require "faker"

module Amber
  # Realistic female fashion copy for dev/test seeds — not generic Commerce.product_name.
  class FashionFaker
    BRANDS = %w[
      &\ Other\ Stories Reformation Sézane Ganni COS Arket Totême Staud Nanushka
      Zimmermann Mango Zara H&M Everlane Aritzia Veja Samsoe\ Samsoe Rouje
      Faithfull\ the\ Brand Baum\ und\ Pferdgarten The\ Frankie\ Shop
    ].freeze

    MATERIALS = %w[
      linen silk cotton wool cashmere denim leather viscose satin knit suede
      merino tweed crepe jersey corduroy chiffon
    ].freeze

    COLORS = %w[
      ivory blush sage terracotta camel charcoal navy burgundy rose gold black
      cream oatmeal rust indigo sand mauve espresso pearl
    ].freeze

    PIECES = {
      "Tops" => [
        "silk camisole", "cashmere turtleneck", "linen button-down", "ribbed tank",
        "oversized poplin shirt", "fine-knit polo", "cropped cardigan", "satin blouse",
        "merino crew neck", "lace-trim tee", "halter knit top", "wrap blouse"
      ],
      "Bottoms" => [
        "high-waist wide-leg trousers", "pleated midi skirt", "straight-leg jeans",
        "tailored culottes", "satin midi skirt", "wool pencil skirt", "linen shorts",
        "cargo trousers", "leather mini skirt", "cropped flares"
      ],
      "Dresses" => [
        "silk slip dress", "wrap midi dress", "linen shirtdress", "knit maxi dress",
        "satin bias-cut dress", "cotton sundress", "wool shirt dress", "crepe column dress"
      ],
      "Shoes" => [
        "pointed-toe ankle boots", "strappy heeled sandals", "leather loafers",
        "ballet flats", "knee-high boots", "platform mules", "suede slingbacks",
        "white leather trainers", "block-heel pumps", "chelsea boots"
      ],
      "Accessories" => [
        "structured crossbody bag", "woven tote", "silk square scarf", "gold hoop earrings",
        "leather belt", "cat-eye sunglasses", "pearl hair clip", "chain necklace",
        "cashmere beanie", "mini shoulder bag"
      ],
      "Outerwear" => [
        "wool wrap coat", "trench coat", "quilted liner jacket", "cropped bomber",
        "oversized blazer", "faux-fur jacket", "denim jacket", "puffer vest",
        "cashmere coat", "leather moto jacket"
      ],
    }.freeze

    OUTFIT_VIBES = [
      "Gallery opening", "Coffee date", "Office chic", "Weekend market",
      "Rainy commute", "Summer wedding guest", "Travel day", "Evening drinks",
      "Brunch with friends", "Capsule workweek", "Date night", "Festival layers"
    ].freeze

    HASHTAGS = %w[#ootd #capsulewardrobe #styleinspo #outfitoftheday #slowfashion #wardrobeaudit].freeze

    # First-person posts as people write them: an observation, then a detail.
    # %{piece} and %{color} are filled per post; most templates use neither.
    POST_OPENERS = [
      "Wore this to work and got two compliments before noon.",
      "Finally styled my %{color} %{piece} and I think I get it now.",
      "Capsule check-in, week three.",
      "Outfit repeat, and honestly still my favourite.",
      "Decluttered three pieces this weekend and kept this one.",
      "Rain all day, so this was the plan.",
      "Took this off the hanger for the first time since spring.",
      "Not sure about the proportions here, tell me honestly.",
      "Packed for four days with one bag and this is day two.",
      "My sister talked me out of returning this and she was right.",
      "Second-hand find, ten minutes from my flat.",
      "This %{piece} is older than my car.",
      "Tried the half-tuck everyone keeps talking about.",
      "Office was freezing so I layered everything.",
      "Same %{piece}, three ways this week.",
      "Dressed for the weather app, not the weather.",
      "First warm day, first time without a coat.",
      "Wedding guest look number two of the summer.",
      "Kept it simple for a long day on my feet.",
      "Bought this on a whim in January and only now wore it.",
      "Mending pile finally done, so this is back in rotation.",
      "Colour I never thought I could wear, and here we are.",
      "Late to the %{color} trend, but I'm here now.",
      "Quick one before work.",
      "Trying to wear what I own before buying anything new this month.",
      "Swapped my usual trainers for these and walked twice as slowly.",
      "Lunch with old friends, so a bit more effort than usual.",
      "My mum's %{piece} from the nineties, still perfect.",
      "Laundry day outfit, but it worked out.",
      "Shot this in the hallway because the light was actually good.",
      "The %{piece} that started my whole capsule.",
      "Went to the market in this and nobody stared, so it's a win.",
      "Re-dyed this %{piece} and it feels new.",
      "Evening drinks, kept the flats in my bag.",
      "Thrifted the whole look for less than a takeaway.",
      "Cost-per-wear on this is finally under a pound.",
      "Trying out more %{color} after the wardrobe audit.",
      "Weekend uniform, no thinking required.",
      "Travel day, comfort first.",
      "Asked for opinions last week and this is the result.",
    ].freeze

    POST_DETAILS = [
      "The sleeves are a touch long but I like how they fall.",
      "Hemmed it myself and it took two evenings.",
      "Would size down next time.",
      "Washes well, which is all I really ask.",
      "Still deciding whether the belt helps or not.",
      "Shoes are borrowed and I'm not giving them back.",
      "The fabric creases if you look at it, but I've made peace with that.",
      "Bag is ancient and holding up fine.",
      "Paired it with the only scarf I own.",
      "Felt underdressed for about five minutes, then forgot about it.",
      "Kept the jewellery to one piece.",
      "Pockets. That's the review.",
      "Waistband is generous, so I tucked it.",
      "Linen goes soft after a few washes, give it time.",
      "Walked about twelve thousand steps and my feet are fine.",
      "Sun came out at four, of course.",
      "Not everything has to match, I'm learning.",
      "Swapped the buttons and it looks twice the price.",
      "Wool itches a bit at the collar, so a tee underneath.",
      "Would not wear this on a bike.",
      "It's warmer than it looks.",
      "My partner says it looks like a uniform. I'm keeping it anyway.",
      "The colour is closer to the second photo.",
      "Fits better since I took it to the tailor.",
      "Took ages to find trousers the right length.",
      "Somehow survived a coffee spill.",
      "Five years old and still going.",
      "Got caught in a downpour and it dried in an hour.",
      "This is the third time this month and I'm not sorry.",
      "Probably needs a steam, but here we are.",
      "Wish it came in more colours.",
      "Soft enough to sleep in, not that I have.",
      "Wore a slip underneath because the light goes straight through.",
      "Planning to wear it with boots once it gets colder.",
      "Still on the fence about the length.",
      "Matched my nails to the lining by accident.",
      "Swapped the laces for ribbon and I'm thrilled.",
      "Packs flat, which matters more than I expected.",
      "Got asked where it's from twice.",
      "Not sponsored, I just like it.",
    ].freeze

    FIRST_NAMES = %w[
      Ingrid Sofie Nora Emma Maja Ida Thea Hedda Live Tuva Selma Astrid Sigrid Frida Hanne
      Marte Kari Silje Ane Mari Julie Camilla Amalie Eline Vilde Linnea Elise Malin
      Charlotte Hannah Chloe Amira Leila Zoe Lucia Mei Priya Nadia Yasmin Clara Elena Ines
    ].freeze

    LAST_NAMES = %w[
      Hansen Johansen Olsen Larsen Andersen Pedersen Nilsen Kristiansen Jensen Karlsen
      Berg Haugen Hagen Bakke Solberg Lie Dahl Lund Moen Strand Eriksen Bjerke Nygaard
      Svendsen Holm Ahmed Khan Nguyen Silva Rossi Novak Kowalski Mehta Okafor Laurent
    ].freeze

    ITEM_NOTES = [
      "Pairs with %{color} accessories.",
      "Dry clean only, bought on sale at %{brand}.",
      "Needs hemming; otherwise a perfect %{occasion} piece.",
      "Cost-per-wear finally under £2.",
      "Runs small in the shoulders.",
      "Button on the left cuff is loose.",
      "Gift from my sister.",
      "Second-hand, original tags still in the pocket.",
      "Bobbles a little under the arms.",
      "Best with a belt.",
      "Wash cold, hang dry.",
      "Bought for a wedding, worn more since.",
      "Slightly see-through in daylight.",
      "Keeps its shape after washing.",
      "Lining is torn near the hem; on the mending list.",
      "Colour faded nicely after a summer.",
      "Borrowed so often it should be shared custody.",
      "Swapped the buttons for brass ones.",
      "Too warm for indoors.",
      "Wish I had bought two.",
    ].freeze

    OCCASIONS = Item::OCCASIONS
    SEASONS = Item::SEASONS
    MOODS = Item::MOOD_EFFECTS
    SIZES = %w[XXS XS S M L XL].freeze

    class << self
      def item_title(category: nil)
        cat = category || PIECES.keys.sample
        piece = PIECES.fetch(cat).sample
        color = COLORS.sample
        "#{color.capitalize} #{piece}"
      end

      def item_attributes(category: nil)
        cat = category || PIECES.keys.sample
        {
          title: item_title(category: cat),
          category: cat,
          color: COLORS.sample,
          brand: BRANDS.sample,
          material: MATERIALS.sample,
          size: SIZES.sample,
          season: SEASONS.sample,
          occasion_tags: OCCASIONS.sample,
          mood_effect: MOODS.sample,
          spark_joy: [ true, true, true, false ].sample,
          price_cents: rand(2_900..28_900),
          times_worn: rand(0..40),
          last_worn_on: rand(1..120).days.ago.to_date,
          purchase_date: rand(30..800).days.ago.to_date,
          lifecycle_state: "active",
          metadata: { notes: item_note },
        }
      end

      def outfit_name = "#{OUTFIT_VIBES.sample} — #{SEASONS.sample}"

      def outfit_description
        layering = PIECES.values.flatten.sample(2)
        [
          "Built around texture and proportion — #{MATERIALS.sample} with #{COLORS.sample} accents.",
          "A #{OCCASIONS.sample} look that repeats well in a capsule wardrobe.",
          "Layering play: #{layering.first} over #{layering.last}.",
        ].sample
      end

      def post_body
        opener = POST_OPENERS.sample.gsub("%{piece}", PIECES.values.flatten.sample).gsub("%{color}", COLORS.sample)
                                    .gsub("%{occasion}", OCCASIONS.sample.to_s.tr("_", " "))
        body = "#{opener} #{POST_DETAILS.sample}"
        # Most people tag sparingly; a third of posts carry none.
        tags = HASHTAGS.sample(rand(0..2))
        tags.empty? ? body : "#{body} #{tags.join(" ")}"
      end

      # Engagement has a long tail: most posts get a handful of likes, a few
      # get hundreds, and roughly one in a hundred travels far.
      def likes_count
        gaussian = Math.sqrt(-2 * Math.log(1 - rand)) * Math.cos(2 * Math::PI * rand)
        likes = Math.exp(2 + 1.2 * gaussian)
        likes *= rand(20..80) if rand < 0.01
        likes.round
      end

      # People show up as "Ingrid", "Ingrid S." or "Ingrid Solberg".
      def user_display_name
        first = FIRST_NAMES.sample
        case rand
        when 0...0.6 then first
        when 0.6...0.85 then "#{first} #{LAST_NAMES.sample[0]}."
        else "#{first} #{LAST_NAMES.sample}"
        end
      end

      def user_email
        Faker::Internet.unique.email(name: user_display_name)
      end

      private

      def item_note
        ITEM_NOTES.sample.gsub("%{color}", COLORS.sample).gsub("%{brand}", BRANDS.sample)
                         .gsub("%{occasion}", OCCASIONS.sample.to_s.tr("_", " "))
      end
    end
  end
end
