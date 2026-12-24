# frozen_string_literal: true

require_relative "helper"
require "webrick"
require_relative "../lib/master/browser_replay"

# The replay origin answers the document and admitted same-origin resources,
# and refuses everything else. No browser binary runs here: the test speaks to
# the replay server the way the browser would.
class TestBrowserReplay < Minitest::Test
  URI_DOC = URI("http://example.test/report")

  def response(body, type = "text/html; charset=utf-8")
    result = Net::HTTPOK.new("1.1", "200", "OK")
    result["Content-Type"] = type
    result.define_singleton_method(:body) { body }
    result
  end

  def build(document: response("<h1>Hei</h1>"), &fetch)
    fetch ||= ->(_target, _request, max_bytes:, timeout:) { response("body{}", "text/css") }
    @replay = Master::BrowserReplay::Replay.new(URI_DOC, document, fetch)
  end

  def teardown
    @replay&.close
  end

  def origin
    @replay.arguments[1][%r{\Ahttp://127\.0\.0\.1:\d+}]
  end

  def request(method, path, headers = {})
    Net::HTTP.start(URI(origin).host, URI(origin).port) do |http|
      klass = method == "POST" ? Net::HTTP::Post : Net::HTTP::Get
      message = klass.new(path, headers)
      http.request(message)
    end
  end

  def test_serves_the_document_and_counts_its_bytes
    build
    result = request("GET", "/report")

    assert_equal "200", result.code
    assert_equal "<h1>Hei</h1>", result.body
    assert_equal 1, @replay.count
    assert_equal "<h1>Hei</h1>".bytesize, @replay.bytes
    assert_equal "no-store", result["cache-control"]
    assert_includes result["content-security-policy"], "default-src 'none'"
  end

  def test_serves_an_admitted_same_origin_resource_and_records_its_digest
    build
    result = request("GET", "/assets/site.css")

    assert_equal "200", result.code
    assert_equal "body{}", result.body
    assert_equal 1, @replay.resources.size
    assert_equal Digest::SHA256.hexdigest("body{}"), @replay.resources.first.fetch(:sha256)
    assert_equal "http://example.test/assets/site.css", @replay.resources.first.fetch(:url)
  end

  def test_refuses_a_method_that_is_not_get
    build
    result = request("POST", "/report")

    assert_equal "403", result.code
    assert_equal 0, @replay.count
    assert_equal 1, @replay.refused
  end

  def test_refuses_a_document_navigation_to_a_resource
    build
    result = request("GET", "/assets/site.css", "sec-fetch-dest" => "document")

    assert_equal "403", result.code
    assert_equal 0, @replay.resources.size
  end

  def test_refuses_a_resource_the_fetch_guard_rejects
    build { |_target, _request, max_bytes:, timeout:| response("GIF89a", "image/gif") }
    result = request("GET", "/assets/logo.gif")

    assert_equal "403", result.code
    assert_empty @replay.resources
    assert_equal 1, @replay.refused
  end

  def test_refuses_a_resource_beyond_the_remaining_budget
    build { |_target, _request, max_bytes:, timeout:| response("x" * (max_bytes + 1), "text/css") }
    result = request("GET", "/assets/big.css")

    assert_equal "403", result.code
    assert_empty @replay.resources
  end

  def test_refuses_requests_past_the_resource_limit
    build
    Master::BrowserReplay::RESOURCE_LIMIT.times { assert_equal "200", request("GET", "/assets/site.css").code }
    result = request("GET", "/assets/site.css")

    assert_equal "403", result.code
    assert_equal Master::BrowserReplay::RESOURCE_LIMIT, @replay.count
  end

  def test_refuses_a_document_larger_than_the_total_budget
    build(document: response("x" * (Master::BrowserReplay::TOTAL_BYTES + 1)))
    result = request("GET", "/report")

    assert_equal "403", result.code
    assert_equal 0, @replay.bytes
  end

  def test_refuses_to_start_on_a_production_host
    error = assert_raises(Master::BrowserReplay::Denied) do
      Master::BrowserReplay.new(env: { "MASTER_PRODUCTION" => "1" }, request: ->(*) {}, runner: nil)
    end

    assert_includes error.message, "production"
  end

  def test_refuses_to_start_without_an_isolated_host
    error = assert_raises(Master::BrowserReplay::Denied) do
      Master::BrowserReplay.new(env: {}, request: ->(*) {}, runner: nil)
    end

    assert_includes error.message, "isolated"
  end
end
