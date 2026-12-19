# frozen_string_literal: true

module Amber
  # The four looks on the home page: each an outfit and its garments, listed
  # from the legs up so a coat follows the trousers it goes over.
  #
  # A signed-in reader's own outfits come first, then looks put together from
  # DressingRoom::FALLBACK. Those ship with the app, pictures included: until
  # 2026-12-17 they came from a demo account production never had, and the
  # mannequin stood there undressed.
  module HomeLooks
    COUNT = 4

    # A look with no outfit name of its own takes the name for its place, so
    # the page never shows a numbered placeholder.
    NAME_KEYS = %i[weekend studio dinner morning].freeze

    # photo is an attachment, or the asset path of a garment the app ships.
    Garment = Data.define(:title, :color, :category, :zone, :photo)
    Look = Data.define(:name, :garments, :image) do
      # The track's captions: the whole outfit first, then one per garment.
      def captions(whole) = [ whole ] + garments.map(&:title)
    end

    # Where on the body a shape is worn, which sets its place in LAYER_ORDER.
    ZONE_BY_SHAPE = {
      beanie: :crown, scarf: :neck, sunglasses: :eyes, earrings: :ears, bag: :hand,
      boots: :feet, trainers: :feet,
      trousers: :legs, jeans: :legs, shorts: :legs, skirt: :legs,
      dress: :dress, shirtdress: :dress,
      coat: :torso, blazer: :torso, sweater: :torso, blouse: :torso, tee: :torso
    }.freeze

    # Listed first to last, so a hem falls over the boots, a coat comes after
    # the trousers and the
    # sunglasses after the hat.
    LAYER_ORDER = %i[feet legs dress torso hand neck crown ears eyes].freeze

    module_function

    def looks_for(user = nil, suggestion: nil)
      own = outfit_looks(user&.outfits)
      if user && suggestion&.any?
        garments = owned_garments(user, suggestion.item_ids)
        own.unshift(Look.new(name: I18n.t("home.mannequin.todays_look"), garments:, image: nil)) if garments.any?
      end
      looks = own + fallback_looks
      looks.first(COUNT).each_with_index.map do |look, index|
        look.name.present? ? look : look.with(name: I18n.t("home.looks.names.#{NAME_KEYS.fetch(index)}"))
      end
    end

    def outfit_looks(scope)
      return [] unless scope

      scope.with_images_for_display.limit(COUNT).filter_map do |outfit|
        garments = outfit.items.map do |item|
          garment(item.title, item.color, item.category, photo: item.photos.first)
        end
        image = outfit.image.attachment if outfit.image.attached?
        Look.new(name: outfit.name, garments: layered(garments), image: image) if garments.any?
      end
    end

    # Look n wears the n-th garment of each body region.
    def fallback_looks
      Array.new(COUNT) do |index|
        garments = DressingRoom::FALLBACK.filter_map do |key, rows|
          row = rows[index]
          garment(row[:title], row[:color], DressingRoom::FALLBACK_CATEGORY.fetch(key), photo: row[:photo]) if row
        end
        Look.new(name: nil, garments: layered(garments), image: nil)
      end
    end

    def stylist_recommendation(user)
      return if user.guest?
      bot = User.find_by(email_address: "master@amber.local", bot: true)
      return unless bot

      latest = user.sent_messages.where(recipient: bot).where("LOWER(body) LIKE ?", "/style %").maximum(:id)
      return unless latest

      user.recommendations.active.where(kind: :outfit, outfit_id: nil, item_id: nil).recent.limit(40).find do |row|
        row.metadata.to_h["source"] == "master_stylist" && row.metadata["request_id"] == latest
      end
    end

    def stylist_garments(user, recommendation)
      return [] unless recommendation&.user_id == user.id

      ids = Array(recommendation.metadata.to_h["item_ids"])
      return [] unless ids.size.between?(1, 8) && ids.all? { |id| id.is_a?(Integer) && id.positive? }

      owned_garments(user, ids)
    end

    def owned_garments(user, ids)
      items = user.items.in_rotation.with_photos_for_display.where(id: ids).to_a
      return [] unless items.size == ids.uniq.size

      layered(items.map { |item| garment(item.title, item.color, item.category, photo: item.photos.first) })
    end

    def garment(title, color, category, photo: nil)
      shape = GarmentSilhouette.shape_for(title: title, category: category)
      Garment.new(title: title, color: color, category: category,
                  zone: ZONE_BY_SHAPE.fetch(shape, :torso), photo: photo)
    end

    def layered(garments)
      garments.sort_by { |garment| LAYER_ORDER.index(garment.zone) }
    end
  end
end
