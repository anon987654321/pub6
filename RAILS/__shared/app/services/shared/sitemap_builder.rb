# frozen_string_literal: true

require "erb"

module Shared
  # Renders a sitemaps.org urlset from plain entries — one XML writer shared
  # by every app instead of each hand-rolling its own escaping/formatting.
  #
  # Plain string building with every value escaped: Builder::XmlMarkup took
  # 0.4s for 14k entries on the workstation and several seconds on vm23's one
  # vCPU, against 0.006s for this (2026-11-26).
  class SitemapBuilder
    # alternates: [{ hreflang: "nb", href: "https://brgen.no/" }, ...]
    #             rendered as <xhtml:link rel="alternate" hreflang= href=/>.
    # images:     [{ loc: "https://.../photo.jpg", title: "...", caption: "..." }]
    #             rendered as <image:image>, Google's image sitemap extension.
    # Both default to nil, so a plain entry renders exactly as before.
    Entry = Data.define(:loc, :lastmod, :changefreq, :priority, :alternates, :images) do
      def initialize(loc:, lastmod: nil, changefreq: nil, priority: nil, alternates: nil, images: nil)
        super
      end
    end

    URLSET_NS = "http://www.sitemaps.org/schemas/sitemap/0.9"
    XHTML_NS = "http://www.w3.org/1999/xhtml"
    IMAGE_NS = "http://www.google.com/schemas/sitemap-image/1.1"

    # The caller owns eligibility and ordering. Bound both relations and
    # preloaded collections before constructing entries.
    DEFAULT_RECORD_CAP = 2_000

    # alternates and images accept a static array or a callable for per-record
    # values; a callable receives the record and returns its array.
    def self.entries_for(records, changefreq:, priority:, cap: DEFAULT_RECORD_CAP, alternates: nil, images: nil)
      records = records.respond_to?(:limit) ? records.limit(cap) : records.take(cap)
      records.map do |record|
        Entry.new(
          loc: yield(record),
          lastmod: record.updated_at,
          changefreq:,
          priority:,
          alternates: resolve(alternates, record),
          images: resolve(images, record)
        )
      end
    end

    def self.resolve(value, record)
      value.respond_to?(:call) ? value.call(record) : value
    end
    private_class_method :resolve

    def self.render(entries)
      new(entries).render
    end

    def initialize(entries)
      @entries = entries
    end

    def render
      xml = +%(<?xml version="1.0" encoding="UTF-8"?>\n)
      xml << open_urlset
      @entries.each { |entry| xml << url(entry) }
      xml << "</urlset>\n"
    end

    private

    # Declare a namespace only when an entry uses it, so a plain urlset keeps
    # the exact bytes it rendered before hreflang and image support arrived.
    def open_urlset
      namespaces = [ %(xmlns="#{URLSET_NS}") ]
      namespaces << %(xmlns:xhtml="#{XHTML_NS}") if any?(&:alternates)
      namespaces << %(xmlns:image="#{IMAGE_NS}") if any?(&:images)
      "<urlset #{namespaces.join(' ')}>\n"
    end

    def any?(&block)
      @entries.any? { |entry| Array(block.call(entry)).any? }
    end

    def url(entry)
      fields = { loc: entry.loc, lastmod: entry.lastmod&.iso8601, changefreq: entry.changefreq,
                 priority: entry.priority }
      body = fields.filter_map { |tag, value| "<#{tag}>#{escape(value)}</#{tag}>" unless value.nil? }
      body.concat(Array(entry.alternates).map { |alternate| alternate_tag(alternate) })
      body.concat(Array(entry.images).map { |image| image_tag(image) })
      "<url>#{body.join}</url>\n"
    end

    def alternate_tag(alternate)
      %(<xhtml:link rel="alternate" hreflang="#{escape(alternate.fetch(:hreflang))}" ) +
        %(href="#{escape(alternate.fetch(:href))}"/>)
    end

    def image_tag(image)
      inner = +"<image:loc>#{escape(image.fetch(:loc))}</image:loc>"
      inner << "<image:title>#{escape(image[:title])}</image:title>" if image[:title]
      inner << "<image:caption>#{escape(image[:caption])}</image:caption>" if image[:caption]
      "<image:image>#{inner}</image:image>"
    end

    def escape(value)
      ERB::Util.html_escape(value)
    end
  end
end
