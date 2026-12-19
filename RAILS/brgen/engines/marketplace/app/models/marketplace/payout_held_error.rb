# frozen_string_literal: true

module Marketplace
  # Raised by Payout#release! while the Norwegian return window still holds
  # the payout. The payouts controller used to classify the guard by matching
  # the message substring "held", so rewording the raise turned the held case
  # into a generic failure notice and any unrelated ArgumentError carrying the
  # word into a held notice. The raise and the rescue form one owned contract,
  # on the OutOfStockError precedent.
  class PayoutHeldError < ArgumentError; end
end
