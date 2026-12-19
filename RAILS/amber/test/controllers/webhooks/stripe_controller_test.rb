# frozen_string_literal: true

require "test_helper"
require_relative "../../../../__shared/test/env_overrides"

class Webhooks::StripeControllerTest < ActionDispatch::IntegrationTest
  include EnvOverrides

  test "only the signed subscription body can grant Amber Premium" do
    user = User.create!(email_address: "stripe-#{SecureRandom.hex(4)}@example.com", password: "long-password")
    subscription = { id: "sub_amber_test", status: "active", customer: "cus_amber_test",
                     metadata: { plan: "amber_premium_monthly", user_id: user.id.to_s } }
    body = { type: "customer.subscription.created", data: { object: subscription } }.to_json
    secret = SecureRandom.hex(32)
    timestamp = Time.current.to_i
    digest = OpenSSL::HMAC.hexdigest("SHA256", secret, "#{timestamp}.#{body}")
    headers = { "CONTENT_TYPE" => "application/json", "Stripe-Signature" => "t=#{timestamp},v1=#{digest}" }

    with_env("STRIPE_WEBHOOK_SECRET" => secret) do
      assert_no_difference -> { Shared::BillingSubscription.count } do
        post webhooks_stripe_path, params: body + " ", headers: headers
        assert_response :unauthorized
      end
      2.times do
        post webhooks_stripe_path, params: body, headers: headers
        assert_response :ok
      end
      row = Shared::BillingSubscription.where(stripe_subscription_id: subscription[:id]).sole
      assert_equal user.id, row.user_id
      assert_equal "amber_premium_monthly", row.plan_key
      assert_equal "active", row.status
      assert user.reload.entitled_to?(LiveStream.new(id: 1, ticketed: true))
    end
  end
end
