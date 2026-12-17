# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "net/http"
require "uri"

module Shared
  # Generates a product photo on Replicate, cached by prompt so a reseed costs
  # nothing. Returns nil when no token is configured, so seeding still runs.
  class ProductImage
    MODEL = "black-forest-labs/flux-1.1-pro"
    ENDPOINT = "https://api.replicate.com/v1/models/#{MODEL}/predictions"
    TEMPLATE = "%s, professional product photograph, centred on a neutral seamless " \
               "background, soft diffused studio light, no text, no logo, no watermark"

    class << self
      def cache_dir = Rails.root.join("storage/product_images")

      def for(description)
        prompt = format(TEMPLATE, description.to_s.strip)
        path = cache_dir.join("#{Digest::SHA256.hexdigest("#{MODEL}:#{prompt}")}.jpg")
        return path if path.exist?
        return nil if ENV["REPLICATE_API_TOKEN"].to_s.strip.empty?

        url = generate(prompt)
        url ? download(url, path) : nil
      end

      def generate(prompt)
        uri = URI(ENDPOINT)
        request = Net::HTTP::Post.new(uri)
        request["Authorization"] = "Bearer #{ENV.fetch("REPLICATE_API_TOKEN")}"
        request["Content-Type"] = "application/json"
        request["Prefer"] = "wait"
        request.body = JSON.generate(
          input: { prompt: prompt, aspect_ratio: "1:1", output_format: "jpg", safety_tolerance: 2 }
        )

        response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, read_timeout: 180) do |http|
          http.request(request)
        end
        return nil unless response.code.to_i.between?(200, 299)

        output = JSON.parse(response.body)["output"]
        output.is_a?(Array) ? output.first : output
      rescue StandardError
        nil
      end

      def download(url, path)
        # The URL comes from a remote API answer, so the shared outbound policy
        # owns destination, timeouts and byte cap, not a hand-rolled read.
        response = Shared::OutboundHttp.request(URI(url), max_body: Shared::OutboundHttp::MAX_MEDIA_BODY)
        body = response.body.to_s
        return nil if body.empty?

        FileUtils.mkdir_p(path.dirname)
        tmp = Pathname("#{path}.tmp")
        File.binwrite(tmp, body)
        File.rename(tmp, path)
        path
      rescue StandardError
        nil
      end
    end
  end
end
