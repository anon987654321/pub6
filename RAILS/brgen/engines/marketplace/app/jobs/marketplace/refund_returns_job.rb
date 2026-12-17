# frozen_string_literal: true

module Marketplace
  # Sends the refunds that failed when the parcel came back. Nothing else asked
  # again, so one timeout left the buyer without the goods or the money.
  class RefundReturnsJob < ApplicationJob
    queue_as :default
    limits_concurrency to: 1, key: "marketplace-refund-returns", duration: 15.minutes, on_conflict: :discard

    def perform
      Marketplace::Return.refund_owed.strict_loading(false).find_each(&:retry_refund!)
    end
  end
end
