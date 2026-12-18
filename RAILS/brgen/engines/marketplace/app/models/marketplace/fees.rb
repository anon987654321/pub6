# frozen_string_literal: true

module Marketplace
  # The marketplace's take, kept as arithmetic with no record behind it so the
  # rate can be read, tested and changed without a migration. The default is
  # zero basis points: the seller receives what the buyer paid, and nothing in
  # the payout path moves until an operator sets the rate.
  module Fees
    DEFAULT_BPS = 0
    FULL_BPS = 10_000

    def self.rate_bps
      bps = ENV.fetch("MARKETPLACE_PLATFORM_FEE_BPS", DEFAULT_BPS).to_i
      bps.clamp(0, FULL_BPS)
    end

    # Rounded to the nearest cent. A half cent rounds up, which favours the
    # marketplace by one cent rather than the seller by one cent.
    def self.take_cents(total_cents, bps: rate_bps)
      total = total_cents.to_i
      return 0 if total <= 0

      (total * bps.to_i.clamp(0, FULL_BPS) / FULL_BPS.to_f).round
    end

    def self.net_cents(total_cents, bps: rate_bps)
      [total_cents.to_i - take_cents(total_cents, bps:), 0].max
    end
  end
end
