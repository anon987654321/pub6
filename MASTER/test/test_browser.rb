# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/browser"

class TestBrowser < Minitest::Test
  def setup
    @io = StringIO.new
    @ledger = Master::Ledger.new
    @seen = []
  end

  def html(body)
    response = Net::HTTPOK.new("1.1", "200", "OK")
    response["Content-Type"] = "text/html; charset=utf-8"
    response.define_singleton_method(:body) { body }
    response
  end

  def redirect(url)
    response = Net::HTTPFound.new("1.1", "302", "Found")
    response["Location"] = url
    response
  end

  def browse(args, responses: [], env: {})
    request = lambda do |uri, outgoing, **limits|
      @seen << uri.to_s
      assert_equal "GET", outgoing.method
      assert_nil outgoing["Cookie"]
      assert_nil outgoing["Authorization"]
      assert_equal 1_000_000, limits.fetch(:max_bytes)
      responses.shift || flunk("unexpected request")
    end
    Master::Browser.new(env: env, io: @io, ledger: @ledger, request: request).run(args)
  end

  def require_parser
    require "nokogiri"
  rescue LoadError
    skip "optional local HTML5 parser unavailable"
  end

  def test_extract_and_paginate_same_origin_without_scripts
    require_parser
    first = html('<title>News</title><main>First<script>secret()</script></main><a class="next" href="/two">Next</a>')
    second = html('<main>Second</main><a href="/three" class="next">Next</a>')
    result = browse(["https://example.org/", "--select", "main", "--next", ".next", "--pages", "2"], responses: [first, second])
    assert_equal "PASS", result.status
    assert_equal %w[https://example.org/ https://example.org/two], @seen
    data = JSON.parse(@io.string)
    assert_equal [["First"], ["Second"]], data.fetch("pages").map { |page| page.fetch("matches") }
    assert_equal "https://example.org/three", data.fetch("next_url")
    assert_equal Digest::SHA256.hexdigest(first.body), @ledger.receipts.first.before
  end

  def test_external_redirect_does_not_make_a_second_request
    require_parser
    result = browse(["https://example.org/"], responses: [redirect("https://other.example/")])
    assert_equal "REFUSED", result.status
    assert_equal ["https://example.org/"], @seen
  end

  def test_page_cycle_and_ambiguous_next_are_not_success
    require_parser
    page = html('<main>Text</main><a class="next" href="/">Next</a>')
    result = browse(["https://example.org/", "--next", ".next", "--pages", "2"], responses: [page])
    assert_equal "INCONCLUSIVE", result.status
    assert_equal ["https://example.org/"], @seen
    assert_equal 1, @ledger.receipts.size

    two = html('<a class="next" href="/one">1</a><a class="next" href="/two">2</a>')
    assert_equal "REFUSED", browse(["https://example.org/", "--next", ".next", "--pages", "2"], responses: [two]).status
  end

  def test_invalid_links_do_not_discard_an_observed_page
    require_parser
    page = html('<main>Observed</main><a href="http://[invalid">Bad</a><a href="/next">Good</a>')
    assert_equal "PASS", browse(["https://example.org/", "--select", "main"], responses: [page]).status
    data = JSON.parse(@io.string).fetch("pages").first
    assert_equal ["Observed"], data.fetch("matches")
    assert_equal [{"text" => "Good", "url" => "https://example.org/next"}], data.fetch("links")
  end

  def test_refuses_production_and_invalid_urls_before_parser_or_network
    assert_equal "REFUSED", browse(["https://example.org/"], env: {"MASTER_PRODUCTION" => "1"}).status
    %w[http://example.org/ https://user:pass@example.org/ https://example.org:8443/ file:///etc/passwd].each do |uri|
      assert_equal "REFUSED", browse([uri]).status
    end
    assert_equal "REFUSED", browse(["https://example.org/", "--pages", "2"]).status
    assert_empty @seen
  end
end
