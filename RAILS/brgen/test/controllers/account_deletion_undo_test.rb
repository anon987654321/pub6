# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

# Nobody can sign in to an account scheduled for deletion, so keeping it is a
# link in the mail sent at that moment. Paid plans stop renewing the same day.
class AccountDeletionUndoTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper
  include ActiveJob::TestHelper

  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    host! "brgen.no"
    @user = User.strict_loading(false).create!(email_address: "angre-#{SecureRandom.hex(4)}@brgen.no",
                                               password: "password123", city: City.find_by!(domain: "brgen.no"))
  end

  teardown { ActsAsTenant.current_tenant = nil }

  test "the mailed link keeps the account, and works once" do
    link = delete_account_and_read_link

    get link
    assert_response :success
    assert_predicate @user.reload, :deletion_pending?, "opening a link in a mail scanner must not undo anything"

    post keep_account_path, params: { token: Rack::Utils.parse_query(URI(link).query)["token"] }
    assert_redirected_to new_session_path
    assert_nil @user.reload.deletion_scheduled_at
    assert_nil @user.deleted_at

    get link
    assert_redirected_to new_session_path
  end

  test "a made-up link opens nothing" do
    @user.schedule_deletion!

    post keep_account_path, params: { token: @user.signed_id(purpose: :something_else) }

    assert_redirected_to new_session_path
    assert_predicate @user.reload, :deletion_pending?
  end

  test "a plan Stripe still renews ends with its period" do
    row = Shared::BillingSubscription.create!(user: @user, plan_key: "brgen_business_presence", status: "active",
                                              stripe_subscription_id: "sub_1", stripe_customer_id: "cus_1")
    calls = []
    record = lambda do |path, form|
      calls << [ path, form ]
      {}
    end

    Shared::StripeBilling.stub(:configured?, true) do
      Shared::StripeBilling.stub(:post, record) { 2.times { Shared::EndSubscriptionsJob.perform_now(@user.id) } }
    end

    assert_equal [ [ "/subscriptions/sub_1", { "cancel_at_period_end" => "true" } ] ], calls
    assert_predicate row.reload, :cancel_at_period_end?
  end

  private

  def delete_account_and_read_link
    post session_path, params: { email_address: @user.email_address, password: "password123" }
    mails = capture_emails do
      perform_enqueued_jobs(only: ActionMailer::MailDeliveryJob) { delete account_path }
    end
    mails.sole.text_part.body.to_s[%r{https://\S+}]
  end
end
