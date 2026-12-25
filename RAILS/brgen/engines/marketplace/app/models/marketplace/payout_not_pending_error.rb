# frozen_string_literal: true

module Marketplace
  # Raised by Payout#release! when the payout is not pending (already sent,
  # blocked or voided). The payouts controller rescues this type, not every
  # ArgumentError, so a bug inside the transfer code is not shown to a seller
  # as "not pending". Still an ArgumentError for any caller that rescued one.
  class PayoutNotPendingError < ArgumentError; end
end
