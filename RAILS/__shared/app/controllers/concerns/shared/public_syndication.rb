# frozen_string_literal: true

# ActionView loads builder only for .builder templates; this feed builds XML directly.
require "builder"

module Shared
  # Syndicate only the bounded, explicitly public projection chosen by the app.
  # No viewer context, attachments, coordinates, author identities or cached
  # copies of content that could subsequently become private.
  module PublicSyndication
    extend ActiveSupport::Concern
    LIMIT = 30

    def feed
      return head :not_found unless public_feed_available?

      xml = ::Builder::XmlMarkup.new
      xml.instruct! :xml, version: "1.0", encoding: "UTF-8"
      xml.rss(version: "2.0") do
        xml.channel do
          xml.title public_feed_name
          xml.link root_url
          xml.description public_feed_name
          public_feed_records.limit(LIMIT).each do |record|
            url = post_url(record)
            xml.item do
              xml.title helpers.strip_tags(public_feed_title(record).to_s).squish.truncate(160)
              xml.link url
              xml.guid url, isPermaLink: true
              xml.pubDate record.created_at.rfc2822
            end
          end
        end
      end
      response.headers["Cache-Control"] = "private, no-store"
      render plain: xml.target!, content_type: "application/rss+xml"
    end

    private

    def public_feed_available? = true
  end
end
