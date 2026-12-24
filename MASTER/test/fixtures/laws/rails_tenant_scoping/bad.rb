# frozen_string_literal: true

class Export
  def self.sitemap_posts
    Post.all
  end

  def self.each_event(&block)
    Event.find_each(&block)
  end

  def self.open_listings
    Listing.where(status: "open")
  end
end
