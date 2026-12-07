# frozen_string_literal: true

class RobotsController < ApplicationController
  # Private, per-user and transactional paths. OAI-SearchBot and every other
  # crawler read the same list, so it is written once.
  PRIVATE_PATHS = %w[
    /conversations /messages /admin /confirm_email/ /location /nearby
    /profile /likes /dislikes /matches /next /cart
  ].freeze

  # Rendered per-request (not a static file) because brgen serves many city
  # domains and vertical subdomains — the Sitemap: line must point back at
  # whichever host was actually requested, which a static public/robots.txt
  # cannot do.
  def show
    render plain: <<~ROBOTS, content_type: "text/plain"
      User-agent: OAI-SearchBot
      Allow: /
      #{disallow_private}

      User-agent: ChatGPT-User
      Allow: /

      User-agent: GPTBot
      Disallow: /

      User-agent: Google-Extended
      Disallow: /

      User-agent: *
      #{disallow_private}

      Sitemap: #{request.base_url}/sitemap.xml
    ROBOTS
  end

  private

  def disallow_private = PRIVATE_PATHS.map { |path| "Disallow: #{path}" }.join("\n")
end
