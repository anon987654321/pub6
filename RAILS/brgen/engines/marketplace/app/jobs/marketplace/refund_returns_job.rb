# frozen_string_literal: true

module Marketplace
  # Sends the refunds that failed when the parcel came back. Nothing else asked
  # again, so one timeout left the buyer without the goods or the money.
  class RefundReturnsJob < ApplicationJob
    queue_as :default
    limits_concurrency to: 1, key: "marketplace-refund-returns", duration: 15.minutes, on_conflict: :discard

    def perform
      # One refund that raises must not strand the refunds after it.
      Marketplace::Return.refund_owed.strict_loading(false).find_each do |return_row|
        return_row.retry_refund!
      rescue StandardError => e
        Ground::Swallow.log(e, context: "RefundReturnsJob##{return_row.id}") if defined?(Ground::Swallow)
      end
    end
  end
end
