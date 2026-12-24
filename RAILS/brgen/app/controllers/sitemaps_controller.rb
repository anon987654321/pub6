# frozen_string_literal: true

class SitemapsController < ApplicationController
  include Shared::Sitemapable
  include Shared::PublicSyndication

  # One route serves every city domain and every vertical subdomain — the
  # active subapp is resolved the same way the rest of the app resolves it
  # (Brgen::DomainRegistry), so this needs no per-subdomain route wiring.
  # Trending is an aggregate over the whole tagging window, not a page of rows —
  # it earns a tighter cap than the per-model one.
  HASHTAG_CAP = 200
  # What each subapp's sitemap lists beside its root. Personal profiles and
  # private conversations (dating, messenger, ai) are never indexed: public pages only.
  SECTIONS = {
    tv: %i[tv_entries],
    playlist: %i[playlist_entries],
    takeaway: %i[food_entries],
    marketplace: %i[marketplace_entries category_entries food_entries],
    maps: %i[maps_entries],
    dating: [], messenger: [], ai: []
  }.freeze
  # The city site itself.
  CITY_SECTIONS = %i[posts_entries community_entries hashtag_entries user_entries].freeze

  private

  def public_feed_available? = Current.subapp.nil? && Current.city_record.present?
  def public_feed_name = Current.city_name
  def public_feed_records = Post.fresh.in_current_city.merge(Post.visible_to(nil)).where(latitude: nil, longitude: nil)
  def public_feed_title(record) = record.title

  # The default branch sorts Post.hot (a julianday expression no index can
  # serve) over up to 2,000 rows, then communities, users and listings, on 44
  # domains; posts move faster than the shared hour, so half an hour here.
  def sitemap_ttl = 30.minutes

  def sitemap_entries
    subapp = Brgen::DomainRegistry.resolve(request.host).subapp
    root = Shared::SitemapBuilder::Entry.new(loc: root_url, changefreq: "daily", priority: "1.0",
                                             alternates: root_alternates)
    urls = [ about_url ]
    urls << food_about_url if subapp == :marketplace
    [ root, *about_entries(*urls), *SECTIONS.fetch(subapp, CITY_SECTIONS).flat_map { |section| send(section) } ]
  end

  # The city feed exists in the domain language and in English (LocalizedRequest
  # reads ?locale=). The sitemap names both, plus x-default at the plain root,
  # matching the hreflang links the layout emits.
  def root_alternates
    base = root_url
    [
      { hreflang: "nb", href: "#{base}?locale=nb" },
      { hreflang: "en", href: "#{base}?locale=en" },
      { hreflang: "x-default", href: base },
    ]
  end

  # in_current_city is the city scoping, and it lives on the models: CityScoped
  # for the ones with their own city_id, TenantedThrough for Tv::Video and
  # Marketplace::Deal, which have none and reach a city through a parent. It is
  # written at every call site rather than left to acts_as_tenant's default
  # scope because a sitemap that forgets the city is how oshlo.no listed
  # Bergen's posts, and a default_scope is not something a reader can see.
  def posts_entries
    entries_for(Post.hot.in_current_city.merge(Post.visible_to(nil)), changefreq: "daily", priority: "0.6") { |p| post_url(p) }
  end

  def community_entries
    entries_for(Community.in_current_city.where.not(privacy: "private"), changefreq: "weekly", priority: "0.5") { |c| community_url(c) }
  end

  # Public profiles whose home-city hint is this city. User is not a tenant row
  # and its in_current_city is strict about nil city_id — see the scope.
  # Dating/messenger stay unsitemapped.
  def user_entries
    entries_for(User.public_profiles.in_current_city, changefreq: "weekly", priority: "0.4") { |u| user_url(u) }
  end

  # Hashtags are global by design — a tag is not a city's property. Which is
  # also why one cache entry serves every host: trending is a JOIN + GROUP BY +
  # ORDER BY COUNT(*) over the whole tagging window, and it was recomputed on
  # every crawler hit on all 44 domains for a result none of them varied.
  # Community.popular_cached is the same medicine for the same query shape.
  def hashtag_entries
    tags = Rails.cache.fetch("sitemap/hashtags/#{HASHTAG_CAP}", expires_in: 1.hour) do
      Hashtag.trending.limit(HASHTAG_CAP).to_a
    end
    entries_for(tags, changefreq: "daily", priority: "0.4", cap: HASHTAG_CAP) { |t| hashtag_url(t.name) }
  end

  def tv_entries
    entries_for(Tv::Channel.publicly_visible.in_current_city, changefreq: "weekly", priority: "0.6") { |c| tv.channel_url(c) } +
      entries_for(Tv::Video.publicly_visible.in_current_city, changefreq: "monthly", priority: "0.5") { |v| tv.video_url(v) }
  end

  def playlist_entries
    entries_for(Playlist::Playlist.public_playlists.in_current_city, changefreq: "weekly", priority: "0.6") { |p| playlist.playlist_url(p) } +
      entries_for(Playlist::Set.publicly_listed.in_current_city, changefreq: "weekly", priority: "0.5") { |s| playlist.set_url(s) }
  end

  def food_entries
    entries_for(Takeaway::Restaurant.indexable.in_current_city, changefreq: "weekly", priority: "0.7") do |r|
      marketplace_food.restaurant_url(r)
    end
  end

  def marketplace_entries
    [ Shared::SitemapBuilder::Entry.new(loc: marketplace.deals_url, changefreq: "daily", priority: "0.6") ] +
      entries_for(Marketplace::Store.publicly_visible.in_current_city, changefreq: "weekly", priority: "0.6") { |s| marketplace.shop_url(s) } +
      entries_for(Marketplace::Listing.publicly_visible.in_current_city, changefreq: "daily", priority: "0.7") { |l| marketplace.listing_url(l) } +
      entries_for(Marketplace::Deal.live.in_current_city, changefreq: "daily", priority: "0.6") { |d| marketplace.deal_url(d) }
  end

  # A city's category pages with enough listings to answer a search for them
  # (Marketplace::Category::INDEXABLE_LISTINGS); the thin ones are noindex.
  def category_entries
    entries_for(Marketplace::Category.indexable_in_current_city, changefreq: "daily", priority: "0.7") do |category|
      marketplace.category_url(category)
    end
  end

  def maps_entries
    entries_for(Place.in_current_city, changefreq: "monthly", priority: "0.6") { |p| maps.place_url(p) }
  end
end
