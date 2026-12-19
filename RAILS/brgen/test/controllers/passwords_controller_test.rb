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
    User.create!(email_address: "reset-#{SecureRandom.hex(4)}@example.com", password: "password12345",
                 city: City.find_by!(domain: "brgen.no"), guest: false)
  end

  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    host! "brgen.no"
  end

  test "the forgot-password form renders from the shared engine" do
    get new_password_url
    assert_response :success
    assert_includes response.body, I18n.t("auth.forgot_title")
    assert_includes response.body, "auth_form"
  end

  # has_secure_password ignores an empty string, so the update succeeds and
  # changes nothing; the page must not report a new password.
  test "a blank new password is refused and changes nothing" do
    user = User.create!(email_address: "blank-#{SecureRandom.hex(4)}@example.com", password: "password12345",
                        city: City.find_by!(domain: "brgen.no"), guest: false)
    digest = user.password_digest
    token = user.password_reset_token

    patch password_url(token), params: { password: "", password_confirmation: "" }

    assert_redirected_to edit_password_url(token)
    assert_equal I18n.t("account_security.password_blank"), flash[:alert]
    assert_equal digest, user.reload.password_digest
  end
end
