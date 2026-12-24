# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../lib/shared/index_now"

# The payload is what a search engine parses, so its shape is pinned here. The
# network call is not tested; the local CI has no business pinging Bing.
class IndexNowTest < Minitest::Test
  KEY = "0123456789abcdef0123456789abcdef"

  def with_key(value)
    old = ENV["INDEXNOW_KEY"]
    ENV["INDEXNOW_KEY"] = value
    yield
  ensure
    ENV["INDEXNOW_KEY"] = old
  end

  def test_key_accepts_the_documented_shape_and_rejects_short_values
    with_key(KEY) { assert_equal KEY, Shared::IndexNow.key }
    with_key("short") { assert_nil Shared::IndexNow.key }
    with_key("bad key with spaces") { assert_nil Shared::IndexNow.key }
    with_key(nil) { refute Shared::IndexNow.enabled? }
  end

  def test_payload_names_the_host_key_and_key_file
    payload = Shared::IndexNow.payload(host: "bsdports.org", urls: ["https://bsdports.org/ports/git"], key: KEY)

    assert_equal "bsdports.org", payload[:host]
    assert_equal KEY, payload[:key]
    assert_equal "https://bsdports.org/#{KEY}.txt", payload[:keyLocation]
    assert_equal ["https://bsdports.org/ports/git"], payload[:urlList]
  end

  def test_payload_deduplicates_and_caps_the_url_list
    urls = Array.new(10_005) { |i| "https://bsdports.org/p/#{i}" } + ["https://bsdports.org/p/0"]
    payload = Shared::IndexNow.payload(host: "bsdports.org", urls: urls, key: KEY)

    assert_equal Shared::IndexNow::MAX_URLS, payload[:urlList].size
    assert_equal payload[:urlList].uniq, payload[:urlList]
  end

  def test_submit_skips_without_a_key_or_urls
    assert_equal :skipped, Shared::IndexNow.submit(host: "bsdports.org", urls: ["https://x/"], key: nil)[:status]
    assert_equal :skipped, Shared::IndexNow.submit(host: "bsdports.org", urls: [], key: KEY)[:status]
  end
end
