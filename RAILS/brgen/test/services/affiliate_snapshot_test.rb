# frozen_string_literal: true

require "test_helper"
require "tempfile"

class AffiliateSnapshotTest < ActiveSupport::TestCase
  setup do
    @previous = ENV.to_h.slice("TRADEDOUBLER_APPROVED_HOSTS", "TRADEDOUBLER_SITE_ID", "TRADEDOUBLER_MARKET")
    ENV["TRADEDOUBLER_APPROVED_HOSTS"] = "brgen.no"
    ENV["TRADEDOUBLER_SITE_ID"] = "12345"
    ENV["TRADEDOUBLER_MARKET"] = "NO"
  end

  teardown do
    %w[TRADEDOUBLER_APPROVED_HOSTS TRADEDOUBLER_SITE_ID TRADEDOUBLER_MARKET].each { |key| ENV[key] = @previous[key] }
  end

  test "refuses oversized and non-object streams before writes" do
    assert_raises(ArgumentError) { Shared::AffiliateSnapshot.load_bytes!("x" * (Shared::AffiliateSnapshot::MAX_BYTES + 1)) }
    assert_raises(ArgumentError) { Shared::AffiliateSnapshot.load_bytes!("[]") }
  end

  test "load preserves freshness and refuses a different publisher" do
    seen = 1.hour.ago.change(usec: 0)
    Shared::AffiliateProduct.create!(
      source: "tradedoubler", external_id: "snapshot-coat", market: "NO", title: "Wool coat",
      click_url: "http://pdt.tradedoubler.com/click?a(12345)p(7)url(https%3A%2F%2Fexample.org)", in_stock: true,
      placeholder: false, last_seen_at: seen
    )

    Dir.mktmpdir do |dir|
      path = File.join(dir, "catalogue.json")
      Shared::AffiliateSnapshot.export!(path)
      Shared::AffiliateProduct.find_by!(source: "tradedoubler", external_id: "snapshot-coat").destroy!
      Shared::AffiliateSnapshot.load_bytes!(File.binread(path))
      row = Shared::AffiliateProduct.find_by!(source: "tradedoubler", external_id: "snapshot-coat")
      assert_equal seen, row.last_seen_at
      assert_equal "Wool coat", row.title
      assert_equal "https://pdt.tradedoubler.com/click?a(12345)p(7)url(https%3A%2F%2Fexample.org)", row.click_url
      refute Shared::Tradedoubler.tracking_url?(row.click_url, site_id: "99999")
      refute row.placeholder
      assert row.tracked, "a loaded snapshot row is already proven tracked"
      ENV["TRADEDOUBLER_SITE_ID"] = "99999"
      assert_raises(ArgumentError) { Shared::AffiliateSnapshot.load!(path) }
    end
  end
end
