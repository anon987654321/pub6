# frozen_string_literal: true

class SitemapsController < ApplicationController
  include Shared::Sitemapable

  private

  def sitemap_entries
    [
      entry(root_url, changefreq: "daily", priority: "1.0"),
      entry(resources_url, changefreq: "daily", priority: "0.8"),
      entry(food_listings_url, changefreq: "daily", priority: "0.9"),
      *listing_entries,
      *resource_entries,
    ]
  end

  def listing_entries
    FoodListing.available.order(updated_at: :desc).limit(2_000).map do |listing|
      entry(food_listing_url(listing), lastmod: listing.updated_at, changefreq: "daily", priority: "0.7")
    end
  end

  def resource_entries
    Resource.verified.order(updated_at: :desc).limit(2_000).map do |resource|
      entry(resource_url(resource), lastmod: resource.updated_at, changefreq: "monthly", priority: "0.6")
    end
  end

  def entry(loc, **attributes)
    Shared::SitemapBuilder::Entry.new(loc:, **attributes)
  end
end
