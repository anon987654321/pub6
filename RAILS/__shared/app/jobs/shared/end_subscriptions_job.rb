# frozen_string_literal: true

module Shared
  # Someone who deletes their account can no longer sign in to cancel what they
  # pay for. Each plan Stripe still renews ends with the period already paid.
  class EndSubscriptionsJob < ApplicationJob
    queue_as :critical

    ENDED = %w[canceled incomplete_expired].freeze

    def perform(user_id)
      return unless Shared::StripeBilling.configured?

      Shared::BillingSubscription.where(user_id:, cancel_at_period_end: false).where.not(status: ENDED).find_each do |row|
        Shared::StripeBilling.end_with_period!(row)
      end
    end
  end
end
