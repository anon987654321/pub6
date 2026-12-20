# frozen_string_literal: true

# Someone who deletes their account can no longer sign in to cancel a Vipps
# Recurring agreement. Mirrors Shared::EndSubscriptionsJob's Stripe leg so the
# entry path cannot outlive the exit path.
class EndVippsAgreementsJob < ApplicationJob
  queue_as :critical
  retry_on Payments::VippsClient::Error, wait: :polynomially_longer, attempts: 5

  def perform(user_id)
    return unless Payments::VippsClient.configured?

    stop_agreements(VippsAgreement.where(user_id:, state: %w[PENDING ACTIVE]))
  end

  private

  # One provider failure must not leave the later agreements charging a person
  # who can no longer sign in to stop them, so try all and retry the rest.
  def stop_agreements(agreements)
    failed = []
    agreements.find_each do |agreement|
      Payments::VippsAdapter.stop_agreement(agreement)
    rescue Payments::VippsClient::Error => error
      Rails.logger.warn("[vipps] agreement #{agreement.id} not stopped: #{error.message}")
      failed << agreement.id
    end
    raise Payments::VippsClient::Error, "agreements not stopped: #{failed.join(', ')}" if failed.any?
  end
end
