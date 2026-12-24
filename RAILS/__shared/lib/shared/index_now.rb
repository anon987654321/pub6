# frozen_string_literal: true

require "json"
require "net/http"
require "uri"

module Shared
  # IndexNow tells Bing, Yandex, Seznam and Naver that a URL changed, so they
  # recrawl it in minutes instead of waiting for their own schedule. Google does
  # not consume IndexNow; submit the sitemap in Search Console for Google.
  #
  # The key is public, not secret: the same string is served at /<key>.txt and
  # sent with each submission, which is how the engine proves the submitter
  # controls the host. It lives in ENV beside the other deploy settings.
  module IndexNow
    ENDPOINT = "https://api.indexnow.org/indexnow"
    # IndexNow accepts 8–128 chars of [A-Za-z0-9-]. A shorter value is refused,
    # and it collides with paths like /llms.txt when served at the root.
    KEY_PATTERN = /\A[A-Za-z0-9-]{8,128}\z/
    MAX_URLS = 10_000

    module_function

    def key
      value = ENV["INDEXNOW_KEY"].to_s.strip
      value if value.match?(KEY_PATTERN)
    end

    def enabled?
      !key.nil?
    end

    def key_location(host:, key: self.key)
      "https://#{host}/#{key}.txt" if key
    end

    # The JSON body IndexNow expects. Pure, so it is tested without a network.
    # urlList is capped: one request carries at most 10,000 URLs.
    def payload(host:, urls:, key: self.key)
      {
        host: host,
        key: key,
        keyLocation: key_location(host:, key:),
        urlList: Array(urls).map(&:to_s).uniq.first(MAX_URLS),
      }
    end

    # POST one payload. Returns a plain result hash so a caller (a rake task, a
    # job) can log it without depending on Net::HTTP types.
    def submit(host:, urls:, key: self.key)
      return { status: :skipped, reason: "INDEXNOW_KEY is unset or malformed" } if key.nil?

      body = payload(host:, urls:, key:)
      return { status: :skipped, reason: "no URLs to submit" } if body[:urlList].empty?

      uri = URI(ENDPOINT)
      request = Net::HTTP::Post.new(uri, "Content-Type" => "application/json; charset=utf-8")
      request.body = JSON.generate(body)
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 10, read_timeout: 20) do |http|
        http.request(request)
      end
      { status: response.code.to_i, body: response.body.to_s }
    end
  end
end
