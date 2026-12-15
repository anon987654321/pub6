# frozen_string_literal: true

module Marketplace
  module Payments
    # Takes the money Vipps reserved when the buyer approved the payment.
    #
    # A reservation is not a payment: uncaptured it lapses and goes back to the
    # buyer, and the seller is never paid. It is taken once the goods have gone,
    # which is when Vipps and the consumer rules allow it. A basket is captured
    # line by line, each shop's as it ships.
    #
    # The key is the order's, so a retry after a timeout captures once.
    class VippsCapture
      def self.submit!(order:)
        raise NotConfigured, "Vipps" unless VippsCheckout.configured?

        reference = order.payment_reference.to_s
        raise ArgumentError, "order has no Vipps reference" if reference.empty?

        kind = order.try(:payment_reference_kind) || order.model_name.element
        VippsRefund.call_api(:post, "#{reference}/capture",
                             idempotency_key: "brgen-#{kind}-#{order.id}-capture",
                             body: { modificationAmount: { currency: order.payment_currency, value: order.total_cents.to_i } })
        order.update_columns(payment_captured_at: Time.current, updated_at: Time.current)
        order
      end
    end
  end
end
