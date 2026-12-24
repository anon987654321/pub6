# frozen_string_literal: true

require "test_helper"

class TwoFactorTest < ActionDispatch::IntegrationTest
  setup do
    host! "brgen.no"
    @user = User.create!(email_address: "totp-#{SecureRandom.hex(4)}@example.com", password: "password12345",
                         city: City.find_by!(domain: "brgen.no"), guest: false)
    # The cache store holds TOTP consumption markers across runs (the test
    # database does not), so every test starts from an empty one.
    Rails.cache.clear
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
    # enable's code consumed its step; a step behind is a fresh code.
    post two_factor_verify_path, params: { code: code_for_step(-1) }
    get account_path
    assert_response :success
  end

  test "dropping the browser session does not drop the code it still owes" do
    enable
    sign_in
    cookies.delete(Rails.application.config.session_options.fetch(:key))
    get account_path
    assert_redirected_to two_factor_setup_path

    post two_factor_verify_path, params: { code: code_for_step(-1) }
    cookies.delete(Rails.application.config.session_options.fetch(:key))
    get account_path
    assert_response :success, "a device that gave its code stays signed in"
  end

  test "the page turns two-factor off with a code" do
    enable
    get two_factor_setup_path
    assert_select "button[name=_method][value=patch][formaction=?]", two_factor_setup_path

    post two_factor_setup_path, params: { _method: "patch", code: code_for_step(-1) }
    assert_not @user.reload.otp_enabled?
  end

  test "a verified code cannot verify twice" do
    # A private MemoryStore: the shared store keeps markers across runs (the
    # test database does not), and other tests' consumed steps must not leak
    # into this replay.
    original = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new

    get two_factor_setup_path
    post two_factor_verify_path, params: { code: code_for_step(-1) }
    assert_redirected_to root_path
    get account_path
    assert_response :success

    sign_in
    replay = code_for_step(1)
    post two_factor_verify_path, params: { code: replay }
    assert_redirected_to root_path

    sign_in
    post two_factor_verify_path, params: { code: replay }
    assert_redirected_to two_factor_setup_path
  ensure
    Rails.cache = original
  end

  private

  def sign_in = post(session_path, params: { email_address: @user.email_address, password: "password12345" })

  def code = ROTP::TOTP.new(@user.reload.otp_secret).now

  # A code for a named 30-second step off the current one. Wall-clock offsets
  # like "31 seconds ago" straddle step boundaries depending on where inside
  # the window the test runs; step arithmetic does not.
  def code_for_step(offset)
    totp = ROTP::TOTP.new(@user.reload.otp_secret)
    totp.at((Time.current.to_i / 30 + offset) * 30 + 1)
  end

  def enable
    get two_factor_setup_path
    post two_factor_setup_path, params: { code: }
    assert @user.reload.otp_enabled?
  end
end
