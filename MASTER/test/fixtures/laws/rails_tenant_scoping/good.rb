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

  # A row bound by a key, a foreign key to a variable, an association, a time
  # window or a scalar read is not a tenant-wide enumeration.
  def self.bound_lookups(since, me, record)
    Store.where(slug: params[:id]).first
    OpeningHour.where(restaurant_id: @restaurant.id)
    Block.where(blocked_id: me.id).pluck(:blocker_id)
    ActiveStorage::Attachment.where(record: record, name: "photos")
    OutboundClick.where(created_at: since..).count
    Post.where(id: [ 1, 2 ])
    find_by_slug_or_id(Community.all, params[:community_id])
    Partner::Membership.where(status: "pending").find(params[:id])
    FediFollow.where(fedi_actor: @actor).destroy_all
    EmailSubscription.where(email: email)
    City.where(domain: domain).order(:id)
  end
end

# Owner-scoped job: city is not the axis
BillingSubscription.where(user_id: user.id).find_each { }
