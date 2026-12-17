# frozen_string_literal: true

require "test_helper"

# Shared::OutboundClick receives an unauthenticated, CSRF-exempt beacon, and
# SQLite does not enforce varchar limits — so the engine clips epi, merchant
# and surface to its own stated maxima. Pinned from a consumer because the
# engine suite boots without Rails; the engine-side contract pin is part of
# the accepted concern-test follow-up (see RAILS/COUNCIL_LOGS).
class SharedOutboundClickClippingTest < ActiveSupport::TestCase
  test "record clips unbounded beacon fields to the stated maxima" do
    click = Shared::OutboundClick.record(
      app: "bsdports",
      url: "https://shop.example/item",
      surface: "s" * 500,
      merchant: "m" * 900,
      epi: "e" * 5000,
    )

    assert_equal Shared::OutboundClick::SURFACE_MAX, click.surface.length
    assert_equal Shared::OutboundClick::MERCHANT_MAX, click.merchant.length
    assert_equal Shared::OutboundClick::EPI_MAX, click.epi.length
    assert_equal "shop.example", click.url_host
  end

  test "record keeps clean fields intact" do
    click = Shared::OutboundClick.record(
      app: "bsdports",
      url: "https://shop.example/item",
      surface: "port_show",
      merchant: "Shop Example",
      epi: "epi-123",
    )

    assert_equal "port_show", click.surface
    assert_equal "Shop Example", click.merchant
    assert_equal "epi-123", click.epi
  end

  test "record refuses values that are not absolute http(s) URLs" do
    assert_nil Shared::OutboundClick.record(app: "bsdports", url: "javascript:alert(1)")
    assert_nil Shared::OutboundClick.record(app: "bsdports", url: "relative/path")
  end
end
