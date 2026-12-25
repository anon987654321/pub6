# frozen_string_literal: true

module Shared
  # A name that carries its own digest never changes under that name, so the
  # browser may keep it for a year and never ask again. Propshaft's digest is
  # eight characters; Rails' static handler only treats a long digest as a
  # fingerprint, so these files were being served with the one hour meant for
  # robots.txt and the service worker, and every visit after the first hour
  # fetched them again. This sits in front of the static handler and says so.
  class ImmutableAssets
    FINGERPRINTED = %r{\A/assets/.+-[0-9a-f]{8,64}\.[A-Za-z0-9]+\z}
    VALUE = "public, max-age=31536000, immutable"

    def initialize(app)
      @app = app
    end

    def call(env)
      status, headers, body = @app.call(env)
      return [ status, headers, body ] unless status == 200 && env["PATH_INFO"].to_s.match?(FINGERPRINTED)

      headers = headers.dup
      headers["cache-control"] = VALUE
      [ status, headers, body ]
    end
  end
end
