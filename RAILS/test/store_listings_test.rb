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

  def test_every_public_product_has_a_domain_based_draft
    assert_equal %w[amber brgen bsdports dating maps marketplace master messenger radio takeaway tv], @listings.keys.sort

    @listings.each_value do |row|
      host = row.fetch("website").delete_prefix("https://").delete_suffix("/")
      assert_equal "unverified", row.fetch("publication_status")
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

  def test_city_and_vertical_searches_do_not_create_clone_listings
    assert_includes @listings.fetch("brgen").fetch("search_queries"), "oshlo.no"
    assert_includes @listings.fetch("marketplace").fetch("search_queries"), "markedsplass.oshlo.no"
    assert_includes @listings.fetch("radio").fetch("search_queries"), "playlist.brgen.no"
    refute_includes @listings.fetch("brgen").fetch("search_queries"), "amstrdam.nl"
    assert_equal "distinct_functionality_review", @listings.fetch("radio").fetch("submission_gate")
    assert_equal "native_build_and_review", @listings.fetch("brgen").fetch("submission_gate")
  end

  def test_missing_native_identities_are_not_invented
    %w[master bsdports].each do |key|
      row = @listings.fetch(key)
      assert_equal "native_identity_required", row.fetch("submission_gate")
      assert_nil row.fetch("apple").fetch("bundle_id")
      assert_nil row.fetch("google").fetch("package")
    end
    assert_includes @listings.fetch("bsdports").fetch("search_queries"), "bsdports.net"
    assert_equal "fashion.amber.app", @listings.fetch("amber").fetch("apple").fetch("bundle_id")
  end
end
