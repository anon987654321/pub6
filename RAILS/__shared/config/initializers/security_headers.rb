# frozen_string_literal: true

require "shared/cross_origin_resource_policy"

# Baseline security headers for every Rails app.
Rails.application.config.action_dispatch.default_headers.merge!(
  "X-Content-Type-Options" => "nosniff",
  "X-Frame-Options" => "SAMEORIGIN",
  "Referrer-Policy" => "strict-origin-when-cross-origin",
  "Cross-Origin-Opener-Policy" => "same-origin",
  # same-origin for pages and JSON; Shared::CrossOriginResourcePolicy relaxes it
  # to cross-origin for images and Active Storage files, which webmail and the
  # other city domains embed.
  "Cross-Origin-Resource-Policy" => "same-origin",
  "X-Permitted-Cross-Domain-Policies" => "none",
  # Nearby and dating pages call navigator.geolocation; MASTER's face (tilt and
  # shake) and RAILS' parallax read the motion sensors. Closing those here while
  # relayd allows them made local and production disagree. No page asks the
  # browser for ad topics, so browsing-topics stays closed.
  #
  # In production relayd overwrites this header (`match response header set
  # "Permissions-Policy"` for every backend), so OPENBSD/mirror/etc/relayd.conf
  # decides. Keep the two in agreement.
  "Permissions-Policy" => "accelerometer=(self), browsing-topics=(), camera=(), geolocation=(self), gyroscope=(self), microphone=(self), payment=(), usb=()",
  "X-XSS-Protection" => "0",
)

Rails.application.config.middleware.use Shared::CrossOriginResourcePolicy
