# frozen_string_literal: true
#
# Law: MINIMUM_EXPRESSION — the take is arithmetic, and arithmetic is tested.

require "minitest/autorun"
require_relative "../brgen/engines/marketplace/app/models/marketplace/fees"

# The marketplace took nothing until now: no fee existed anywhere in its models.
# The take lives in one pure module so the rate can be read without a record and
# the seller's net can be tested without a database. Default is zero, so nothing
# in the payout path moved when this landed.
class PlatformFeeTest < Minitest::Test
  def test_the_default_take_is_nothing
    assert_equal 0, Marketplace::Fees.take_cents(10_000, bps: 0)
    assert_equal 10_000, Marketplace::Fees.net_cents(10_000, bps: 0)
  end

  def test_a_tenth_of_the_price_leaves_nine_tenths
    assert_equal 100, Marketplace::Fees.take_cents(1_000, bps: 1_000)
    assert_equal 900, Marketplace::Fees.net_cents(1_000, bps: 1_000)
  end

  def test_the_take_rounds_to_the_nearest_cent
    assert_equal 25, Marketplace::Fees.take_cents(999, bps: 250)
  end

  def test_a_free_or_negative_order_pays_no_fee
    assert_equal 0, Marketplace::Fees.take_cents(0, bps: 1_000)
    assert_equal 0, Marketplace::Fees.take_cents(-5, bps: 1_000)
  end

  def test_the_rate_is_clamped_between_nothing_and_everything
    assert_equal 1_000, Marketplace::Fees.take_cents(1_000, bps: 50_000)
    assert_equal 0, Marketplace::Fees.net_cents(1_000, bps: 10_000)
  end

  def test_the_environment_sets_the_rate
    original = ENV["MARKETPLACE_PLATFORM_FEE_BPS"]
    ENV["MARKETPLACE_PLATFORM_FEE_BPS"] = "500"

    assert_equal 50, Marketplace::Fees.take_cents(1_000)
  ensure
    ENV["MARKETPLACE_PLATFORM_FEE_BPS"] = original
  end
end
