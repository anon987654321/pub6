# frozen_string_literal: true

require "shared/product_image"

namespace :photos do
  desc "Generate cached product photos for takeaway and marketplace (PHOTO_LIMIT=n)"
  task products: :environment do
    limit = ENV.fetch("PHOTO_LIMIT", "40").to_i
    generated = 0

    attach = lambda do |attachment, label|
      return false if attachment.attached?

      path = Shared::ProductImage.for(label)
      return false unless path

      attachment.attach(io: File.open(path), filename: File.basename(path), content_type: "image/jpeg")
      attachment.attached?
    rescue StandardError => e
      warn "  skipped #{label}: #{e.class}: #{e.message}"
      false
    end

    Takeaway::MenuItem.where.not(name: [ nil, "" ]).limit(limit).find_each do |item|
      generated += 1 if attach.call(item.photo, item.name)
    end

    Takeaway::Restaurant.where.not(name: [ nil, "" ]).limit(limit / 4 + 1).find_each do |place|
      generated += 1 if attach.call(place.cover, place.name.to_s)
    end

    if defined?(Marketplace::Listing)
      Marketplace::Listing.limit(limit).find_each do |listing|
        begin
          next if listing.photos.attached?

          label = listing.try(:title).presence || listing.try(:name).presence || "marketplace listing"
          path = Shared::ProductImage.for(label)
          next unless path

          listing.photos.attach(io: File.open(path), filename: File.basename(path), content_type: "image/jpeg")
          generated += 1
        rescue StandardError => e
          warn "  skipped listing #{listing.id}: #{e.class}: #{e.message}"
        end
      end
    end

    puts "ok photos=#{generated} cached=#{Dir.glob(Shared::ProductImage.cache_dir.join("*.jpg")).size}"
  end
end
