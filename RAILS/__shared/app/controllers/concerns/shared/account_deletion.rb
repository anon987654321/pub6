# frozen_string_literal: true

module Shared
  module AccountDeletion
    extend ActiveSupport::Concern

    private

    def schedule_account_deletion(user)
      user.schedule_deletion!
      Shared::EndSubscriptionsJob.perform_later(user.id) if user.respond_to?(:billing_subscriptions)
      user.end_vipps_agreements_later if user.respond_to?(:end_vipps_agreements_later)
      Shared::AccountDeletionMailer.scheduled(user, request.host).deliver_later unless user.try(:guest?)
    end

    def cancel_account_deletion(user)
      user.update!(deletion_scheduled_at: nil, deleted_at: nil)
    end

    def complete_logout_for(_user)
      terminate_session
    end
  end
end
