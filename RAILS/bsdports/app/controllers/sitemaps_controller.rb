# frozen_string_literal: true

class SitemapsController < ApplicationController
  include Shared::Sitemapable

  # The full ports tree is ~11-12k entries — comfortably under the 50,000
  # sitemaps.org per-file limit, so a single file needs no sitemap index.
  MAX_PORTS = 20_000

  private

  def sitemap_entries
    entries = [
      sitemap_entry(loc: root_url, changefreq: "daily", priority: "1.0"),
      sitemap_entry(loc: categories_url, changefreq: "weekly", priority: "0.7"),
    ]

    Category.find_each do |category|
      entries << sitemap_entry(loc: category_url(category), changefreq: "weekly", priority: "0.6")
    end

    # maintainers#show is public and crawlable.
    Maintainer.find_each do |maintainer|
      entries << sitemap_entry(loc: maintainer_url(maintainer), changefreq: "weekly", priority: "0.4")
    end

    entries.concat(port_entries)
  end

  def sitemap_entry(**attributes)
    Shared::SitemapBuilder::Entry.new(**attributes)
  end

  # lastmod is the ports-tree date; updated_at moves for every port on each
  # re-import, which would tell crawlers the whole tree changed nightly.
  def port_entries
    ports = Port.order(Arel.sql("last_updated IS NULL, last_updated DESC"))
    ports.limit(MAX_PORTS).map do |port|
      sitemap_entry(
        loc: port_url(port),
        lastmod: port.last_updated || port.updated_at,
        changefreq: "weekly",
        priority: "0.6"
      )
    end
  end
end
