# frozen_string_literal: true

class Export
  def self.sitemap_posts
    Post.in_current_city
  end

  def self.each_event(&block)
    Event.in_current_city.find_each(&block)
  end

  def self.open_listings
    Listing.where(status: "open", city_id: Current.city_record&.id)
  end

  def self.admin_everything
    # Explicit unscoped is a deliberate cross-tenant admin path.
    Post.unscoped.where(status: "flagged")
  end

  def self.by_city(city)
    Post.where(city_id: city.id)
  end
end

# Owner-scoped job: city is not the axis
BillingSubscription.where(user_id: user.id).find_each { }
