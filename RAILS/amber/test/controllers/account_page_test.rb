# frozen_string_literal: true

require "test_helper"

# The account page is brgen's and amber's shared view; brgen adds rows through
# an app partial amber does not have, and the page renders without it.
class AccountPageTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  test "scheduling deletion ends the Vipps rail before the login is gone" do
    user = User.strict_loading(false).create!(email_address: "vipps-delete@example.com", password: "password")
    post session_path, params: { email_address: user.email_address, password: "password" }

    assert_enqueued_with(job: EndVippsAgreementsJob) { delete account_path }

    assert_response :redirect
  end

  test "public account deletion guidance is available without signing in" do
    get account_deletion_path
    assert_response :success
    assert_select "a[href=?]", account_path
    assert_select "a[href=?]", privacy_path
    assert_select "form[action=?]", account_path, count: 0
  end

  test "the account page renders its own rows without an app partial" do
    user = User.strict_loading(false).create!(email_address: "konto-amber@example.com", password: "password")
    post session_path, params: { email_address: user.email_address, password: "password" }

    get account_path

    assert_response :success
    assert_select ".account_settings a[href=?]", export_account_path
  end
end
