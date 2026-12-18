# frozen_string_literal: true

require "test_helper"

class AffiliateHealthTest < ActiveSupport::TestCase
  def product(last_seen_at:)
    Shared::AffiliateProduct.create!(
      source: "tradedoubler", external_id: "health-#{SecureRandom.hex(4)}",
      title: "Wool coat", click_url: "https://example.test/h",
      market: "NO", in_stock: true, placeholder: false, last_seen_at:
    )
  end

  test "names an empty catalogue" do
    assert_equal :empty, Shared::AffiliateHealth.snapshot[:state]
  end

  test "names a stale catalogue and recovers when a fresh row arrives" do
    stale = product(last_seen_at: 3.days.ago)

    snapshot = Shared::AffiliateHealth.snapshot
    assert_equal :stale, snapshot[:state]
    assert_operator snapshot[:age], :>, Shared::AffiliateHealth::MAX_AGE

    stale.update_column(:last_seen_at, Time.current)
    assert_equal :ok, Shared::AffiliateHealth.snapshot[:state]
  end

  test "the message names the app and the state" do
    assert_match(/brgen affiliate catalogue is empty/,
                 Shared::AffiliateHealth.message(app: "brgen"))
  end
end
