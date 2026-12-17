# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "fileutils"
require_relative "../config/trym_site"

class TrymSiteTest < Minitest::Test
  def setup
    @root = Dir.mktmpdir
    TrymSite::FILES.values.each do |file, _|
      path = File.join(@root, file)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, "fixture")
    end
    @site = TrymSite.new(->(_env) { [418, {}, []] }, @root)
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  def request(path, host: "trym.amber.nu", method: "GET")
    @site.call("HTTP_HOST" => host, "PATH_INFO" => path, "REQUEST_METHOD" => method)
  end

  def test_only_static_paths_on_trym_origin
    TrymSite::FILES.each do |path, (_, type)|
      status, headers, body = request(path, host: "trym.amber.nu:443")
      assert_equal 200, status
      assert_equal type, headers.fetch("content-type")
      assert_equal ["fixture"], body
      refute headers.key?("set-cookie")
    end
    assert_equal 404, request("/items").first
    assert_equal 404, request("/../config/database.yml").first
    assert_equal 405, request("/", method: "POST").first
    assert_equal 418, request("/", host: "amber.nu").first
    assert_equal 418, request("/", host: "trym.amber.nu.evil.test").first
  end

  def test_head_and_readiness
    assert_empty request("/", method: "HEAD").last
    assert_equal 200, request("/up").first
    File.delete(File.join(@root, "trym/sw.js"))
    assert_equal 503, request("/up").first
    assert_equal 503, request("/sw.js").first
  end
end
