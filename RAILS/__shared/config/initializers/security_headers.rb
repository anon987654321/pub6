# frozen_string_literal: true

require "shared/cross_origin_resource_policy"

# Shared security headers for Rails apps.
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
  # geolocation=(self) — nearby/dating radius controllers call navigator.geolocation.
  # accelerometer/gyroscope=(self) — MASTER's face (tilt + shake) and RAILS
  # parallax-tilt on phones. Blocking them here while relayd allows (self) meant
  # local and production disagreed the same way geolocation=() killed #nearby.
  # browsing-topics=() — no page here asks the browser for ad topics, so none
  # is offered to the third parties a page embeds.
  #
  # relayd preserves each backend's policy, including MASTER's restricted preview.
  "Permissions-Policy" => "accelerometer=(self), browsing-topics=(), camera=(), geolocation=(self), gyroscope=(self), microphone=(self), payment=(), usb=()",
  "X-XSS-Protection" => "0",
)

Rails.application.config.middleware.use Shared::CrossOriginResourcePolicy
