# frozen_string_literal: true

require "stringio"
# Seeds' pinned random source lives in __shared/lib, which the engine's
# Zeitwerk does not manage — db/seeds.rb requires it explicitly, and this
# file is the only other caller, so it requires it too or the test run
# meets a NameError the seed task never sees.
require "shared/seed_forge"

module Amber
  # Credible demo people, wardrobes and looks for development seeds. The Faker
  # flood fills the feed with volume; this adds the dozen entries a demo
  # actually points at — a named wardrobe, a real outfit, a conversation under
  # it. Copy is first-person and specific, and every photograph is one of the
  # app's own generated wardrobe images.
  class EditorialSeed
    CREATORS = [
      { key: "ingrid", email: "ingrid.solberg@amber.local", name: "Ingrid Solberg", location: "Oslo",
        bio: "Capsule wardrobe, mostly second-hand. Buys once, wears it out, mends it twice." },
      { key: "amira", email: "amira.khan@amber.local", name: "Amira Khan", location: "Bergen",
        bio: "Linen in summer, wool in winter, rain in between. Tracks cost per wear like a sport." },
      { key: "sofie", email: "sofie.dahl@amber.local", name: "Sofie Dahl", location: "Trondheim",
        bio: "Office wardrobe with three colours and no exceptions. Tailoring over trends." },
      { key: "nadia", email: "nadia.okafor@amber.local", name: "Nadia Okafor", location: "Oslo",
        bio: "Evening clothes that survive a bike ride home. Satin, but sensible shoes in the bag." },
      { key: "lucia", email: "lucia.rossi@amber.local", name: "Lucia Rossi", location: "Stavanger",
        bio: "Coastal weather, practical layers. Everything has pockets or a use." },
      { key: "mei", email: "mei.nguyen@amber.local", name: "Mei Nguyen", location: "Tromsø",
        bio: "Dresses for -15 and an office. Knitwear collection is the whole personality." },
    ].freeze

    ITEMS = {
      "ingrid" => [
        { title: "Ivory silk camisole", category: "Tops", color: "ivory", material: "silk", brand: "Sézane",
          occasion: "date", season: "Summer", price_cents: 8_900, image: "blush-blouse" },
        { title: "Charcoal wool wrap coat", category: "Outerwear", color: "charcoal", material: "wool", brand: "Totême",
          occasion: "work", season: "Winter", price_cents: 42_900, image: "camel-wrap-coat" },
        { title: "Indigo straight-leg jeans", category: "Bottoms", color: "indigo", material: "denim", brand: "Arket",
          occasion: "casual", season: "All-Season", price_cents: 9_500, image: "indigo-jeans" },
        { title: "Tan leather loafers", category: "Shoes", color: "tan", material: "leather", brand: "Everlane",
          occasion: "work", season: "All-Season", price_cents: 15_900, image: "tan-loafers" },
      ],
      "amira" => [
        { title: "Sage linen button-down", category: "Tops", color: "sage", material: "linen", brand: "COS",
          occasion: "casual", season: "Summer", price_cents: 6_900, image: "breton-tee" },
        { title: "Sage pleated midi skirt", category: "Bottoms", color: "sage", material: "viscose", brand: "& Other Stories",
          occasion: "work", season: "Spring", price_cents: 8_500, image: "sage-midi-skirt" },
        { title: "White leather trainers", category: "Shoes", color: "white", material: "leather", brand: "Veja",
          occasion: "casual", season: "All-Season", price_cents: 12_900, image: "white-trainers" },
        { title: "Tan structured crossbody", category: "Accessories", color: "tan", material: "leather", brand: "Mango",
          occasion: "travel", season: "All-Season", price_cents: 7_900, image: "tan-crossbody" },
      ],
      "sofie" => [
        { title: "Oatmeal cashmere crew neck", category: "Tops", color: "oatmeal", material: "cashmere", brand: "Everlane",
          occasion: "work", season: "Autumn", price_cents: 12_900, image: "oatmeal-cashmere" },
        { title: "Charcoal wide-leg trousers", category: "Bottoms", color: "charcoal", material: "wool", brand: "Arket",
          occasion: "work", season: "All-Season", price_cents: 9_900, image: "charcoal-trousers" },
        { title: "Black ankle boots", category: "Shoes", color: "black", material: "leather", brand: "Ganni",
          occasion: "work", season: "Winter", price_cents: 16_500, image: "black-ankle-boots" },
        { title: "Gold hoop earrings", category: "Accessories", color: "gold", material: "gold", brand: "Staud",
          occasion: "date", season: "All-Season", price_cents: 3_200, image: "gold-hoops" },
      ],
      "nadia" => [
        { title: "Ivory satin slip dress", category: "Dresses", color: "ivory", material: "satin", brand: "Reformation",
          occasion: "formal", season: "Summer", price_cents: 18_900, image: "ivory-slip-dress" },
        { title: "Navy oversized blazer", category: "Outerwear", color: "navy", material: "linen", brand: "COS",
          occasion: "work", season: "Spring", price_cents: 14_900, image: "navy-blazer" },
        { title: "Block-heel pumps", category: "Shoes", color: "black", material: "suede", brand: "Samsoe Samsoe",
          occasion: "formal", season: "All-Season", price_cents: 13_900, image: "block-heel-pumps" },
        { title: "Cat-eye sunglasses", category: "Accessories", color: "tortoise", material: "acetate", brand: "Zara",
          occasion: "travel", season: "Summer", price_cents: 2_900, image: "cateye-sunglasses" },
      ],
      "lucia" => [
        { title: "Rust linen shirtdress", category: "Dresses", color: "rust", material: "linen", brand: "Faithfull the Brand",
          occasion: "travel", season: "Summer", price_cents: 11_900, image: "rust-shirtdress" },
        { title: "Rust silk scarf", category: "Accessories", color: "rust", material: "silk", brand: "Rouje",
          occasion: "casual", season: "All-Season", price_cents: 4_900, image: "rust-scarf" },
        { title: "Sage linen shorts", category: "Bottoms", color: "sage", material: "linen", brand: "Arket",
          occasion: "casual", season: "Summer", price_cents: 6_900, image: "sage-shorts" },
        { title: "Tan loafers", category: "Shoes", color: "tan", material: "leather", brand: "Baum und Pferdgarten",
          occasion: "work", season: "All-Season", price_cents: 14_500, image: "tan-loafers" },
      ],
      "mei" => [
        { title: "Oatmeal ribbed beanie", category: "Accessories", color: "oatmeal", material: "wool", brand: "COS",
          occasion: "casual", season: "Winter", price_cents: 2_900, image: "oatmeal-beanie" },
        { title: "Charcoal wool trousers", category: "Bottoms", color: "charcoal", material: "wool", brand: "Totême",
          occasion: "work", season: "Winter", price_cents: 12_500, image: "charcoal-trousers" },
        { title: "Camel wool wrap coat", category: "Outerwear", color: "camel", material: "wool", brand: "Nanushka",
          occasion: "work", season: "Winter", price_cents: 39_900, image: "camel-wrap-coat" },
        { title: "Black ankle boots", category: "Shoes", color: "black", material: "leather", brand: "Everlane",
          occasion: "casual", season: "Winter", price_cents: 17_900, image: "black-ankle-boots" },
      ],
    }.freeze

    LOOKS = {
      "ingrid" => [
        { name: "Second-hand Saturday", occasion: "casual", season: "Autumn",
          items: [ "Ivory silk camisole", "Indigo straight-leg jeans", "Tan leather loafers" ],
          post: "Whole thing is second-hand except the loafers, which I bought new and have resoled twice. The camisole was a mistake in March and is now the piece I reach for most. #slowfashion",
          comments: [ "The resole is the whole point. My cobbler knows me by name now.",
                      { body: "Which cobbler? I have a pair waiting for exactly this.", reply_to: 0 } ] },
        { name: "Rain-proof office", occasion: "work", season: "Winter",
          items: [ "Charcoal wool wrap coat", "Indigo straight-leg jeans", "Tan leather loafers" ],
          post: "Wool coat over jeans, and the coat does all the work. Two winters in and the shoulders have kept their shape, which is more than I can say for the last one.",
          comments: [ "Wrap coats are the only ones that survive Bergen wind.", "Did you size up for layering?" ] },
      ],
      "amira" => [
        { name: "Linen in the office", occasion: "work", season: "Summer",
          items: [ "Sage linen button-down", "Sage pleated midi skirt", "White leather trainers" ],
          post: "Linen head to toe and trainers for the walk. The skirt creases by ten and I have stopped caring — that is what linen does, and the alternative is not wearing it. #capsulewardrobe",
          comments: [ "Creases are the receipt that it is real linen.", "Same skirt three summers running here. Washes like a dream." ] },
        { name: "Market run", occasion: "casual", season: "Spring",
          items: [ "Sage linen button-down", "White leather trainers", "Tan structured crossbody" ],
          post: "Market, then coffee, then home. The bag fits a book and a bottle of water, which is my entire test for a bag. Trainers are on their third year and the soles are still fine.",
          comments: [ "A bag that fits a book is the only bag worth owning.",
                      { body: "Third year on Vejas is impressive. Mine lasted eighteen months.", reply_to: 0 } ] },
      ],
      "sofie" => [
        { name: "Three-colour workweek", occasion: "work", season: "Autumn",
          items: [ "Oatmeal cashmere crew neck", "Charcoal wide-leg trousers", "Black ankle boots", "Gold hoop earrings" ],
          post: "Oatmeal, charcoal, black. That is the whole office wardrobe and it has not bored me yet. Hoops are the only jewellery I own and they go with all of it. #capsulewardrobe",
          comments: [ "Three colours is genuinely the cheat code.", "Do you rotate the knitwear or wear one until it dies?" ] },
        { name: "Winter tailoring", occasion: "work", season: "Winter",
          items: [ "Oatmeal cashmere crew neck", "Charcoal wide-leg trousers", "Black ankle boots" ],
          post: "Minus eight this morning, so the trousers went over a thermal layer and nobody could tell. Tailoring is warmer than people think when the fabric is wool.",
          comments: [ "How do you keep the crease with a layer underneath?",
                      { body: "Thermal layer under wool trousers is the Tromsø trick too.", reply_to: 0 } ] },
      ],
      "nadia" => [
        { name: "Dinner, then a bike", occasion: "formal", season: "Summer",
          items: [ "Ivory satin slip dress", "Navy oversized blazer", "Cat-eye sunglasses" ],
          post: "Slip dress, blazer, sunglasses, and the heels stayed in the bag until I got there. Sat on a bike in this and nothing tore, which I consider a design achievement. #ootd",
          comments: [ "Blazer over slip dress is undefeated.", { body: "The heels-in-the-bag move is how you survive this city.", reply_to: 0 } ] },
        { name: "Gallery opening", occasion: "formal", season: "Spring",
          items: [ "Ivory satin slip dress", "Navy oversized blazer", "Block-heel pumps" ],
          post: "Block heels, because the gallery floor is stone and I am not twenty-two. Blazer was the only warm thing I owned that did not fight the dress.",
          comments: [ "Block heels are the only heels I trust on stone.", "That blazer has been in three of your posts and I am not complaining." ] },
      ],
      "lucia" => [
        { name: "Coastal summer", occasion: "travel", season: "Summer",
          items: [ "Rust linen shirtdress", "Rust silk scarf", "Tan loafers" ],
          post: "Shirtdress, scarf in the hair when the wind picks up, loafers for the rocks. Three pieces and a whole week of holiday. The scarf is older than my phone.",
          comments: [ "Scarf in the hair is the whole coastal look.", { body: "And it saves you from the wind, which is the real reason.", reply_to: 0 } ] },
        { name: "Shorts and a shirt", occasion: "casual", season: "Summer",
          items: [ "Sage linen shorts", "Rust silk scarf", "Tan loafers" ],
          post: "Linen shorts and a scarf used as a belt because I forgot mine. Ended up liking it more than the belt. Loafers are the only shoes I brought.",
          comments: [ "Improvised belts are always better.", "One pair of shoes for a week is discipline I do not have." ] },
      ],
      "mei" => [
        { name: "Minus fifteen commute", occasion: "work", season: "Winter",
          items: [ "Camel wool wrap coat", "Charcoal wool trousers", "Black ankle boots", "Oatmeal ribbed beanie" ],
          post: "Layers, wool, and a beanie that covers my ears. At minus fifteen the outfit is a survival plan with a colour scheme. The coat is the warmest thing I own.",
          comments: [ "The beanie is doing more work than the coat and I respect it.", { body: "Ears first, always. Everything else is negotiable.", reply_to: 0 } ] },
        { name: "Office, dark at three", occasion: "work", season: "Winter",
          items: [ "Camel wool wrap coat", "Charcoal wool trousers", "Black ankle boots" ],
          post: "It is dark when I arrive and dark when I leave, so the outfit only has to work under office light. Wool trousers, boots, done. No decisions before coffee.",
          comments: [ "The polar night uniform.", "Do you keep shoes at the office? Boots indoors is a whole thing." ] },
      ],
    }.freeze

    def initialize(attach_media: !Shared::DemoMedia.skip_attach?)
      @attach_media = attach_media
    end

    def seed!
      creators = CREATORS.to_h { |row| [ row.fetch(:key), creator(row) ] }
      items = ITEMS.to_h { |key, rows| [ key, rows.to_h { |attrs| [ attrs.fetch(:title), item(creators.fetch(key), attrs) ] } ] }
      LOOKS.each { |key, looks| looks.each { |row| look(creators.fetch(key), row, items.fetch(key), creators) } }
      follow_each_other(creators.values)
    end

    private

    attr_reader :attach_media

    def creator(row)
      user = User.strict_loading(false).find_or_create_by!(email_address: row.fetch(:email)) do |record|
        record.password = record.password_confirmation = Shared::SeedForge.account_password
      end
      profile = user.profile || user.create_profile!
      profile.update!(display_name: row.fetch(:name), bio: row.fetch(:bio),
                      location: row.fetch(:location), visibility: "public")
      user
    end

    def item(user, attrs)
      record = user.items.find_or_initialize_by(title: attrs.fetch(:title))
      record.assign_attributes(
        category: attrs.fetch(:category), color: attrs.fetch(:color), material: attrs.fetch(:material),
        brand: attrs.fetch(:brand), occasion_tags: attrs.fetch(:occasion), season: attrs.fetch(:season),
        price_cents: attrs.fetch(:price_cents), size: "M", lifecycle_state: "active",
        spark_joy: true, times_worn: rand(4..40),
        purchase_date: rand(120..700).days.ago.to_date, last_worn_on: rand(1..14).days.ago.to_date
      )
      record.save!
      attach_photo!(record, attrs[:image]) if attach_media && attrs[:image]
      record
    end

    def look(user, row, items, creators)
      outfit = user.outfits.find_or_initialize_by(name: row.fetch(:name))
      outfit.assign_attributes(occasion: row.fetch(:occasion), season: row.fetch(:season),
                               description: row.fetch(:items).join(", "))
      outfit.save!
      row.fetch(:items).each do |title|
        found = items[title]
        outfit.outfit_items.find_or_create_by!(item: found) if found
      end

      post = user.posts.find_or_create_by!(body: row.fetch(:post)) do |record|
        record.outfit = outfit
        record.item = items[row.fetch(:items).first]
        record.likes_count = rand(18..340)
        record.created_at = rand(6..72).hours.ago
      end
      seed_comments!(post, row.fetch(:comments), creators, user)
      post
    end

    def seed_comments!(post, rows, creators, author)
      ids = {}
      Array(rows).each_with_index do |row, index|
        body, reply_to = row.is_a?(Hash) ? [ row.fetch(:body), row[:reply_to] ] : [ row, nil ]
        # Resolve the commenter before the create: amber's test environment
        # runs strict_loading, so a lazily loaded comment.user is a violation,
        # and the like below wants the user object it already has.
        commenter = commenter(creators, author, index)
        comment = Comment.find_or_create_by!(commentable: post, content: body) do |record|
          record.user = commenter
          record.parent_id = reply_to.nil? ? nil : ids.fetch(reply_to)
          record.created_at = post.created_at + (index + 1).minutes
        end
        ids[index] = comment.id
        # A post's reaction surface is the like button (Likeable), not the
        # wider Shared::Reactable set — a love reaction the feed never
        # renders would be fake data. like! is idempotent, so a second seed
        # pass does not double the count.
        post.like!(commenter)
      end
    end

    def commenter(creators, author, index)
      pool = creators.values.reject { |user| user == author }
      pool[index % pool.size]
    end

    def follow_each_other(users)
      users.each_with_index do |user, index|
        follow = users[(index + 1) % users.size]
        Follow.find_or_create_by!(follower: user, followee: follow)
      end
    end

    # Read lazily, not in a class-body constant: the contract test loads this
    # file on a bare Ruby, where Rails is not defined.
    def wardrobe = Rails.root.join("app/assets/images/wardrobe")

    def attach_photo!(item, image)
      filename = "#{image}.webp"
      path = wardrobe.join(filename)
      return unless path.exist?
      return if item.photos.map { |photo| photo.filename.to_s } == [ filename ]

      item.photos.purge
      item.photos.attach(io: StringIO.new(path.binread), filename:, content_type: "image/webp")
    end
  end
end
