# frozen_string_literal: true

require "minitest/autorun"
require "time"
require_relative "../../app/services/shared/sitemap_builder"

# Guards the require: without it Builder resolved under Shared and every app's /sitemap.xml answered 500.
class SharedSitemapBuilderTest < Minitest::Test
  def test_renders_a_urlset_for_every_entry
    xml = Shared::SitemapBuilder.render([
      Shared::SitemapBuilder::Entry.new(loc: "https://bsdports.org/ports/git"),
      Shared::SitemapBuilder::Entry.new(loc: "https://bsdports.org/", changefreq: "daily", priority: "1.0"),
    ])

    assert_includes xml, "<?xml version=\"1.0\" encoding=\"UTF-8\"?>"
    assert_includes xml, "xmlns=\"http://www.sitemaps.org/schemas/sitemap/0.9\""
    assert_includes xml, "<loc>https://bsdports.org/ports/git</loc>"
    assert_includes xml, "<changefreq>daily</changefreq>"
    assert_equal 2, xml.scan("<url>").size
  end

  def test_emits_lastmod_only_when_given
    stamp = Time.utc(2026, 8, 2, 12, 0, 0)
    dated = Shared::SitemapBuilder::Entry.new(loc: "https://brgen.no/", lastmod: stamp)
    with_stamp = Shared::SitemapBuilder.render([ dated ])
    without = Shared::SitemapBuilder.render([ Shared::SitemapBuilder::Entry.new(loc: "https://brgen.no/") ])

    assert_includes with_stamp, "<lastmod>#{stamp.iso8601}</lastmod>"
    refute_includes without, "<lastmod>"
  end

  def test_entry_projection_caps_cached_collections_and_preserves_order
    stamp = Time.utc(2026, 8, 2)
    record = Struct.new(:id, :updated_at)
    records = [record.new(2, stamp), record.new(1, stamp), record.new(3, stamp)]
    entries = Shared::SitemapBuilder.entries_for(records, changefreq: "daily", priority: "0.6", cap: 2) do |item|
      "https://brgen.no/posts/#{item.id}"
    end
    assert_equal %w[https://brgen.no/posts/2 https://brgen.no/posts/1], entries.map(&:loc)
    assert_equal [stamp, stamp], entries.map(&:lastmod)
    assert_equal ["daily", "daily"], entries.map(&:changefreq)
    assert_equal ["0.6", "0.6"], entries.map(&:priority)
  end

  def test_entry_projection_limits_relations_before_loading
    record = Struct.new(:id, :updated_at).new(1, nil)
    relation = Object.new
    relation.define_singleton_method(:limit) do |cap|
      raise "wrong cap" unless cap == 7
      [record]
    end
    entries = Shared::SitemapBuilder.entries_for(relation, changefreq: "weekly", priority: "0.4", cap: 7) { |item| item.id.to_s }
    assert_equal ["1"], entries.map(&:loc)
  end

  def test_escapes_urls_that_would_break_the_document
    xml = Shared::SitemapBuilder.render([ Shared::SitemapBuilder::Entry.new(loc: "https://brgen.no/search?q=a&b=1") ])

    assert_includes xml, "q=a&amp;b=1"
  end

  # A urlset with no alternates or images must keep the exact bytes it had
  # before hreflang and image support arrived: consumers diff these documents,
  # and an always-on namespace is a byte-level change to every app.
  def test_plain_entries_declare_no_extension_namespaces
    xml = Shared::SitemapBuilder.render([ Shared::SitemapBuilder::Entry.new(loc: "https://bsdports.org/") ])

    assert_includes xml, %(<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">)
    refute_includes xml, "xmlns:xhtml"
    refute_includes xml, "xmlns:image"
  end

  def test_hreflang_alternates_add_the_xhtml_namespace_and_links
    xml = Shared::SitemapBuilder.render([
      Shared::SitemapBuilder::Entry.new(
        loc: "https://brgen.no/",
        alternates: [
          { hreflang: "nb", href: "https://brgen.no/" },
          { hreflang: "en", href: "https://brgen.no/?locale=en" },
        ]
      ),
    ])

    assert_includes xml, %(xmlns:xhtml="http://www.w3.org/1999/xhtml")
    refute_includes xml, "xmlns:image"
    assert_includes xml, %(<xhtml:link rel="alternate" hreflang="nb" href="https://brgen.no/"/>)
    assert_includes xml, %(<xhtml:link rel="alternate" hreflang="en" href="https://brgen.no/?locale=en"/>)
  end

  def test_images_add_the_image_namespace_and_entry_fields
    xml = Shared::SitemapBuilder.render([
      Shared::SitemapBuilder::Entry.new(
        loc: "https://amber.nu/demo/items/1",
        images: [{ loc: "https://amber.nu/photo.jpg", title: "Wool coat", caption: "Front view" }]
      ),
    ])

    assert_includes xml, %(xmlns:image="http://www.google.com/schemas/sitemap-image/1.1")
    refute_includes xml, "xmlns:xhtml"
    assert_includes xml, "<image:image><image:loc>https://amber.nu/photo.jpg</image:loc>" \
                         "<image:title>Wool coat</image:title><image:caption>Front view</image:caption></image:image>"
  end

  # The image sitemap is XML: a query string in a photo URL is escaped like any
  # other loc, so an ampersand never closes the document early.
  def test_image_fields_are_escaped
    xml = Shared::SitemapBuilder.render([
      Shared::SitemapBuilder::Entry.new(
        loc: "https://amber.nu/demo",
        images: [{ loc: "https://amber.nu/p.jpg?w=1&h=2", title: "a & b" }]
      ),
    ])

    assert_includes xml, "p.jpg?w=1&amp;h=2"
    assert_includes xml, "<image:title>a &amp; b</image:title>"
  end

  def test_entry_projection_accepts_per_record_alternates_and_images
    stamp = Time.utc(2026, 8, 2)
    record = Struct.new(:id, :updated_at)
    entries = Shared::SitemapBuilder.entries_for(
      [record.new(9, stamp)], changefreq: "weekly", priority: "0.6",
      alternates: ->(item) { [{ hreflang: "en", href: "https://x/#{item.id}" }] },
      images: ->(item) { [{ loc: "https://x/#{item.id}.jpg" }] }
    ) { |item| "https://x/#{item.id}" }

    assert_equal [{ hreflang: "en", href: "https://x/9" }], entries.first.alternates
    assert_equal [{ loc: "https://x/9.jpg" }], entries.first.images
  end
end
