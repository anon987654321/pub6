# frozen_string_literal: true

require "json"
require "minitest/autorun"
require "open3"
require "rbconfig"

class StoreListingsTest < Minitest::Test
  def setup
    script = File.expand_path("../bin/store-listings", __dir__)
    output, error, status = Open3.capture3(RbConfig.ruby, script)
    assert status.success?, error
    @listings = JSON.parse(output).to_h { |row| [row.fetch("key"), row] }
  end

  def test_only_brgen_and_amber_have_domain_based_drafts
    assert_equal %w[amber brgen], @listings.keys.sort

    @listings.each_value do |row|
      host = row.fetch("website").delete_prefix("https://").delete_suffix("/")
      assert_equal "unverified", row.fetch("publication_status")
      assert_equal "https://#{host}/privacy", row.fetch("privacy_policy_url")
      assert_equal "https://#{host}/account/delete", row.fetch("account_deletion_url")
      assert_includes row.fetch("search_queries"), host
      assert_includes row.fetch("search_queries"), row.fetch("website")
      %w[apple google].each do |store|
        title = row.fetch(store).fetch("name")
        assert_includes title, host
        assert_operator title.length, :<=, 30
      end
      assert_operator row.fetch("apple").fetch("subtitle").length, :<=, 30
      assert_operator row.fetch("google").fetch("short_description").length, :<=, 80
    end
  end

  def test_localized_copy_is_complete_and_bounded
    script = File.expand_path("../bin/store-listings", __dir__)
    %w[en nb].each do |locale|
      output, error, status = Open3.capture3(RbConfig.ruby, script, locale)
      assert status.success?, error
      JSON.parse(output).each do |row|
        assert_equal locale, row.fetch("locale")
        apple = row.fetch("apple")
        google = row.fetch("google")
        assert_operator apple.fetch("keywords").bytesize, :<=, 100
        assert_operator apple.fetch("subtitle").length, :<=, 30
        assert_operator google.fetch("short_description").length, :<=, 80
        assert_operator google.fetch("description").length, :<=, 4_000
        assert_includes google.fetch("description"), row.fetch("website").delete_prefix("https://").delete_suffix("/")
      end
    end
    output, _error, status = Open3.capture3(RbConfig.ruby, script, "xx")
    refute status.success?, output
  end

  def test_city_and_vertical_searches_do_not_create_clone_listings
    assert_includes @listings.fetch("brgen").fetch("search_queries"), "oshlo.no"
    assert_includes @listings.fetch("brgen").fetch("search_queries"), "markedsplass.oshlo.no"
    assert_includes @listings.fetch("brgen").fetch("search_queries"), "playlist.brgen.no"
    refute_includes @listings.fetch("brgen").fetch("search_queries"), "amstrdam.nl"
    assert_includes @listings.fetch("brgen").fetch("search_queries"), "https://playlist.brgen.no"
    refute_includes @listings.fetch("brgen").fetch("search_queries"), "ai.brgen.no"
    assert_equal "native_build_and_review", @listings.fetch("brgen").fetch("submission_gate")
  end

  def test_android_exports_only_the_two_admitted_packages
    script = File.expand_path("../bin/mobile-project", __dir__)
    output, error, status = Open3.capture3(RbConfig.ruby, script, "android")
    assert status.success?, error
    apps = JSON.parse(output)
    assert_equal %w[brgen amber], apps.map { |app| app.fetch("key") }
    assert_equal %w[no.brgen.brgen fashion.amber.app], apps.map { |app| app.fetch("package") }
    assert_includes apps.first.fetch("additionalTrustedOrigins"), "https://playlist.oshlo.no"
    refute_includes apps.first.fetch("additionalTrustedOrigins"), "https://ai.brgen.no"
    assert_empty apps.last.fetch("additionalTrustedOrigins")
    assert_equal "fashion.amber.app", @listings.fetch("amber").fetch("apple").fetch("bundle_id")
  end
end
