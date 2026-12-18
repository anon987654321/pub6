# frozen_string_literal: true

module Marketplace
  # Raised by the consume_stock! guards when a paid order finds the shelf
  # empty. Webhooks::PaymentPaid#mark_paid! refunds on exactly this class: the
  # rescue used to match the message substring "not in stock", so rewording
  # any of the three raises turned the refund path into a webhook redelivery
  # loop and any unrelated RuntimeError carrying the phrase into a refund.
  class OutOfStockError < StandardError; end
end
