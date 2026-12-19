# frozen_string_literal: true

module PasswordResetRequests
  def test_reset_normalizes_the_address_without_disclosing_membership
    user = reset_recipient
    assert_emails 1 do
      post passwords_path, params: { email_address: "  #{user.email_address.upcase}  " }
    end
    assert_equal [user.email_address], ActionMailer::Base.deliveries.last.to
    assert_redirected_to new_session_path
    assert_equal I18n.t("shared.flash.password_reset_sent"), flash[:notice]

    assert_no_emails do
      post passwords_path, params: { email_address: "missing-#{SecureRandom.hex(8)}@example.com" }
    end
    assert_redirected_to new_session_path
    assert_equal I18n.t("shared.flash.password_reset_sent"), flash[:notice]
  end
end
