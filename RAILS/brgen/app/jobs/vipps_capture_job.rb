# frozen_string_literal: true

# Captures every Vipps reservation whose goods have gone. A sweep rather than a
# call from the shipping button, so a refusal or a timeout is tried again
# instead of leaving a shipped parcel unpaid, and one bad order does not stop
# the rest.
class VippsCaptureJob < ApplicationJob
  queue_as :default
  limits_concurrency to: 1, key: "vipps-capture", duration: 15.minutes, on_conflict: :discard

  # Vipps releases a reservation by itself long before this.
  RESERVATION_WINDOW = 180.days

  def perform
    return unless Marketplace::Payments::VippsCheckout.configured?

    # Deliberately city-agnostic payment infrastructure: a shipped parcel must
    # be captured whichever city domain listed it, so the sweep reads orders
    # unscoped rather than waiting for a tenant no background run has.
    due(Marketplace::Order.unscoped.where(fulfilment_status: %w[shipped delivered])).find_each { |order| capture(order) }
    due(Takeaway::Order.unscoped.where(status: %w[out_for_delivery delivered])).find_each { |order| capture(order) }
  end

  private

  def due(orders)
    orders.strict_loading(false).where(payment_provider: "vipps", payment_status: "paid", payment_captured_at: nil)
          .where(paid_at: RESERVATION_WINDOW.ago..)
  end

  def capture(order)
    Marketplace::Payments::VippsCapture.submit!(order:)
  rescue StandardError => error
    Rails.logger.error("[vipps] capture #{order.class.name}##{order.id}: #{error.class}: #{error.message}")
  end
end
