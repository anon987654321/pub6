# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

class TakeawayRefundSweepJobTest < ActiveSupport::TestCase
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.current_tenant = @city
    @owner = User.strict_loading(false).create!(
      email_address: "refund_owner_#{SecureRandom.hex(2)}@brgen.no", password: "password123",
      username: "refund_owner_#{SecureRandom.hex(2)}", guest: false, city: @city,
    )
    @diner = User.strict_loading(false).create!(
      email_address: "refund_diner_#{SecureRandom.hex(2)}@brgen.no", password: "password123",
      username: "refund_diner_#{SecureRandom.hex(2)}", guest: false, city: @city,
    )
    @restaurant = Takeaway::Restaurant.create!(
      user: @owner, name: "Refusjonskjøkkenet #{SecureRandom.hex(2)}", address: "Torget 2",
      cuisine_type: "Norwegian", city: @city, active: true, min_order_cents: 0,
    )
  end

  teardown { ActsAsTenant.current_tenant = nil }

  test "a provider failure leaves the order owed and records the attempt" do
    order = owed_order
    failure = ->(**) { raise Marketplace::Payments::ProviderError, "vipps timeout" }

    Marketplace::Payments::VippsRefund.stub(:submit!, failure) do
      TakeawayRefundSweepJob.perform_now
    end

    order.reload
    assert_equal "paid", order.payment_status, "an unrefunded order must stay paid"
    assert_equal 1, order.refund_failed_attempts
    assert order.refund_failed_at.present?
    assert_includes Takeaway::Order.refund_owed, order
  end

  test "a successful retry clears the failure count" do
    order = owed_order
    order.update_columns(refund_failed_attempts: 2, refund_failed_at: 1.day.ago)
    success = ->(**) { { "state" => "REFUNDED" } }

    Marketplace::Payments::VippsRefund.stub(:submit!, success) do
      TakeawayRefundSweepJob.perform_now
    end

    order.reload
    assert_equal "refunded", order.payment_status
    assert_equal 0, order.refund_failed_attempts
    assert_nil order.refund_failed_at
    assert_not_includes Takeaway::Order.refund_owed, order
  end

  private

  def owed_order
    place_takeaway_order!(
      restaurant: @restaurant, user: @diner, status: "cancelled",
      payment_status: "paid", payment_provider: "vipps", payment_reference: "ref-#{SecureRandom.hex(4)}",
      total_cents: 12_000,
    )
  end
end
