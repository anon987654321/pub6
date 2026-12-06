# frozen_string_literal: true

class HomeController < ApplicationController
  ÅSANE_CENTER = { lat: 60.4669, lng: 5.3256 }.freeze

  allow_unauthenticated_access only: :index

  def index
    @crisis_lines  = Crisis.where(available_24h: true).limit(5)
    @food_listings = FoodListing.available.order(created_at: :desc).limit(20)
    @posts         = Post.recent.includes(:user, :category).limit(5)
    @resources     = Resource.verified.limit(20)
    @mapbox_token  = ENV["MAPBOX_API_KEY"].presence
    @map_points    = map_points
  end

  private

  def map_points
    food_points + resource_points
  end

  def food_points
    @food_listings.map do |listing|
      map_point(listing, type: "food",
                         subtitle: [ listing.city, listing.available_until&.strftime("%b %-d") ].compact.join(" · "))
    end
  end

  def resource_points
    @resources.map do |resource|
      map_point(resource, type: "resource",
                          subtitle: [ resource.resource_type&.humanize, resource.city ].compact.join(" · "))
    end
  end

  def map_point(record, type:, subtitle:)
    {
      type: type,
      title: record.title,
      subtitle: subtitle,
      url: polymorphic_path(record),
      lat: record.latitude || ÅSANE_CENTER[:lat],
      lng: record.longitude || ÅSANE_CENTER[:lng],
    }
  end
end
