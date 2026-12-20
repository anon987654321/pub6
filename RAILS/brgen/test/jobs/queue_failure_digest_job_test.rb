# frozen_string_literal: true

require "test_helper"

class QueueFailureDigestJobTest < ActiveSupport::TestCase
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.current_tenant = @city
    @owner = User.strict_loading(false).create!(
      email_address: "digest_owner_#{SecureRandom.hex(2)}@brgen.no", password: "password123",
      username: "digest_owner_#{SecureRandom.hex(2)}", guest: false, city: @city,
    )
    @diner = User.strict_loading(false).create!(
      email_address: "digest_diner_#{SecureRandom.hex(2)}@brgen.no", password: "password123",
      username: "digest_diner_#{SecureRandom.hex(2)}", guest: false, city: @city,
    )
    @restaurant = Takeaway::Restaurant.create!(
      user: @owner, name: "Digestkjøkkenet #{SecureRandom.hex(2)}", address: "Torget 2",
      cuisine_type: "Norwegian", city: @city, active: true, min_order_cents: 0,
    )
  end

  teardown { ActsAsTenant.current_tenant = nil }

  test "an order whose refund keeps failing is named in the digest" do
    order = place_takeaway_order!(
      restaurant: @restaurant, user: @diner, status: "cancelled",
      payment_status: "paid", payment_provider: "vipps", payment_reference: "ref-#{SecureRandom.hex(4)}",
      total_cents: 12_000,
    )
    order.update_columns(
      refund_failed_attempts: Takeaway::Order::Payment::REFUND_ALERT_AFTER,
      refund_failed_at: Time.current,
    )
    settled = place_takeaway_order!(
      restaurant: @restaurant, user: @diner, status: "cancelled",
      payment_status: "refunded", payment_provider: "vipps", payment_reference: "ref-#{SecureRandom.hex(4)}",
      total_cents: 12_000,
    )
    settled.update_columns(
      refund_failed_attempts: Takeaway::Order::Payment::REFUND_ALERT_AFTER + 2,
      refund_failed_at: Time.current,
    )
    job = QueueFailureDigestJob.new
    job.define_singleton_method(:failed_execution_rows) { [] }

    ActionMailer::Base.deliveries.clear
    job.perform

    mail = ActionMailer::Base.deliveries.last
    assert mail.present?, "a refund failure with no dead letter must still send the digest"
    assert_includes mail.body.to_s, "order #{order.id}"
    assert_includes mail.body.to_s, "#{Takeaway::Order::Payment::REFUND_ALERT_AFTER} failed refund attempt(s)"
    assert_not_includes mail.body.to_s, "order #{settled.id}", "a settled refund is no longer owed"
  end
end
