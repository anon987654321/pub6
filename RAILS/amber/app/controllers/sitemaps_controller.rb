# frozen_string_literal: true

class SitemapsController < ApplicationController
  include Shared::Sitemapable
  include Shared::PublicSyndication

  private

  def public_feed_name = "Amber"
  def public_feed_records = Post.publicly_readable.recent
  def public_feed_title(record) = record.body

  def sitemap_entries
    [
      entry(root_url, changefreq: "daily", priority: "1.0"),
      *about_entries(about_url),
      entry(posts_url, changefreq: "daily", priority: "0.6"),
      *offer_entries,
      *demo_entries,
      *creator_entries,
      *post_entries,
    ]
  end

  def offer_entries
    return [] unless view_context.affiliate_catalog_for(terms: ShopTheLook.catalog_terms, limit: 1).any?

    [ entry(partner_offers_url, changefreq: "daily", priority: "0.6") ]
  end

  # The demo wardrobe is amber's one public catalogue: its page and each garment.
  def demo_entries
    return [] unless Amber::DemoWardrobe.available?

    items = Amber::DemoWardrobe.items.order(updated_at: :desc)
    garments = entries_for(items, changefreq: "monthly", priority: "0.6", cap: 500) { |item| demo_wardrobe_item_url(item) }
    [ entry(demo_wardrobe_url, changefreq: "weekly", priority: "0.8"), *garments ]
  end

  def creator_entries
    entries_for(CreatorProfile.publicly_visible.order(updated_at: :desc), changefreq: "weekly", priority: "0.7") do |profile|
      creator_profile_url(profile.handle)
    end
  end

  def post_entries
    entries_for(Post.publicly_readable.order(updated_at: :desc), changefreq: "monthly", priority: "0.5") do |post|
      post_url(post)
    end
  end

  def entry(loc, **attributes)
    Shared::SitemapBuilder::Entry.new(loc:, **attributes)
  end
end
