# frozen_string_literal: true

# Sends the refunds Vipps refused or timed out on when a paid order was
# cancelled. The idempotency key is the order's own, so a repeat pays back once.
class TakeawayRefundSweepJob < ApplicationJob
  queue_as :default
  limits_concurrency to: 1, key: "takeaway-refunds", duration: 15.minutes, on_conflict: :discard

  def perform
    Takeaway::Order.refund_owed.strict_loading(false).find_each do |order|
      order.refund_cancelled_payment!
    rescue StandardError => error
      # The provider failures inside the order record themselves; this catches
      # anything else so no failed attempt stays only in a log line.
      order.record_refund_failure!(error)
    end
  end
end
