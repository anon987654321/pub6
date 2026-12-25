# frozen_string_literal: true

require "minitest/autorun"
require "rack"
require_relative "../lib/shared/immutable_assets"

# Propshaft names a file by an eight-character digest, which Rails' static
# handler does not recognise as a fingerprint, so every asset was cached for
# the one hour meant for robots.txt and the service worker. A name that carries
# its own digest can never change under that name: it is cached for a year.
class ImmutableAssetsTest < Minitest::Test
  YEAR = "public, max-age=31536000, immutable"

  def respond(path, status: 200, cache: "public, max-age=3600")
    inner = ->(_env) { [ status, { "cache-control" => cache, "content-type" => "text/css" }, [ "body" ] ] }
    Shared::ImmutableAssets.new(inner).call(Rack::MockRequest.env_for(path))
  end

  def test_a_fingerprinted_asset_is_cached_for_a_year
    assert_equal YEAR, respond("/assets/application-82bef39a.css")[1]["cache-control"]
    assert_equal YEAR, respond("/assets/wardrobe/black-ankle-boots-6235ceef.webp")[1]["cache-control"]
    assert_equal YEAR, respond("/assets/@hotwired--stimulus-cbdba481.js")[1]["cache-control"]
  end

  def test_files_that_must_change_keep_the_short_cache
    %w[/robots.txt /manifest.json /service-worker.js /assets/application.css /assets/readme.txt].each do |path|
      assert_equal "public, max-age=3600", respond(path)[1]["cache-control"], path
    end
  end

  def test_a_missing_or_failed_asset_is_not_made_immutable
    assert_equal "no-store", respond("/assets/application-82bef39a.css", status: 404, cache: "no-store")[1]["cache-control"]
  end

  def test_the_body_and_status_pass_through
    status, _headers, body = respond("/assets/application-82bef39a.css")

    assert_equal 200, status
    assert_equal [ "body" ], body
  end
end
