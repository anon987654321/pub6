# frozen_string_literal: true

require "test_helper"
require_relative "../../../__shared/test/password_reset_requests"

# passwords/new and passwords/edit were byte-identical in brgen and bsdports, so
# app_duplication_test asked for them to be extracted; they now live only in
# RAILS/__shared/app/views/passwords. Neither app had a test that rendered them,
# which meant nothing would have caught the extraction resolving to no template
# at all. This is that test.
class PasswordsControllerTest < ActionDispatch::IntegrationTest
  include PasswordResetRequests

  def reset_recipient
    User.create!(email_address: "reset-#{SecureRandom.hex(4)}@example.com", password: "password12345")
  end

  def test_forgot_password_form_renders_from_the_shared_engine
    get new_password_url
    assert_response :success
    assert_includes response.body, I18n.t("auth.forgot_title")
    assert_includes response.body, "auth_form"
  end
end
