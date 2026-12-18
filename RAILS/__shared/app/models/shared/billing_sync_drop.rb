# frozen_string_literal: true

module Shared
  # One row per subscription event that Shared::StripeBilling.sync! could not
  # land: the webhook was already answered 200, Stripe will not redeliver, and
  # a paid subscription is waiting for its entitlement. The raw Stripe object
  # is kept verbatim so reconciliation can replay it once the missing side is
  # known; a later event for the same subscription rewrites the row, matching
  # BillingSubscription's own replay rule. user_missing / plan_missing /
  # user_and_plan_missing name which side was absent.
  class BillingSyncDrop < ApplicationRecord
    self.table_name = "billing_sync_drops"

    validates :stripe_subscription_id, presence: true
  end
end
