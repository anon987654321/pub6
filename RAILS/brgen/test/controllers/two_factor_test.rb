# frozen_string_literal: true

require "test_helper"

class TwoFactorTest < ActionDispatch::IntegrationTest
  setup do
    host! "brgen.no"
    @user = User.create!(email_address: "totp-#{SecureRandom.hex(4)}@example.com", password: "password12345",
                         city: City.find_by!(domain: "brgen.no"), guest: false)
    sign_in
  end

  test "opening the setup page and leaving does not ask for a code at the next sign-in" do
    get two_factor_setup_path
    assert_response :success
    assert_includes response.body, @user.reload.otp_secret.first(4)
    assert_not @user.otp_enabled?

    sign_in
    get account_path
    assert_response :success
  end

  test "a confirmed authenticator is asked for at the next sign-in, and the secret stays hidden" do
    enable
    sign_in
    get account_path
    assert_redirected_to two_factor_setup_path

    follow_redirect!
    assert_not_includes response.body, @user.otp_secret.first(4)
    post two_factor_verify_path, params: { code: }
    get account_path
    assert_response :success
  end

  test "the page turns two-factor off with a code" do
    enable
    get two_factor_setup_path
    assert_select "button[name=_method][value=patch][formaction=?]", two_factor_setup_path

    post two_factor_setup_path, params: { _method: "patch", code: }
    assert_not @user.reload.otp_enabled?
  end

  private

  def sign_in = post(session_path, params: { email_address: @user.email_address, password: "password12345" })

  def code = ROTP::TOTP.new(@user.reload.otp_secret).now

  def enable
    get two_factor_setup_path
    post two_factor_setup_path, params: { code: }
    assert @user.reload.otp_enabled?
  end
end
