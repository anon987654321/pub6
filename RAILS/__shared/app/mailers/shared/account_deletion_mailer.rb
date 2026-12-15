# frozen_string_literal: true

module Shared
  # Sent the moment an account is scheduled for deletion. Nobody can sign in to
  # a departing account, so the link in this mail is the one way to keep it.
  class AccountDeletionMailer < ApplicationMailer
    def scheduled(user, host)
      @deletes_on = user.deletion_scheduled_at
      @keep_url = Rails.application.routes.url_helpers.keep_account_url(
        token: user.keep_account_token, host:, protocol: "https"
      )
      mail to: user.email_address, subject: I18n.t("account.deletion_mail.subject")
    end
  end
end
