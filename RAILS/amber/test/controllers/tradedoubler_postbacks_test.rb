# frozen_string_literal: true

require "test_helper"

class TradedoublerPostbacksTest < ActionDispatch::IntegrationTest
  setup do
    @env = ENV.to_h.slice("TRADEDOUBLER_SITE_ID", "TRADEDOUBLER_WEBHOOK_SECRET")
    ENV["TRADEDOUBLER_SITE_ID"] = "12345"
    ENV["TRADEDOUBLER_WEBHOOK_SECRET"] = "amber-postback-secret"
  end

  teardown do
    %w[TRADEDOUBLER_SITE_ID TRADEDOUBLER_WEBHOOK_SECRET].each { |key| ENV[key] = @env[key] }
  end

  test "accepts only authenticated conversions for Amber's publisher site" do
    payload = { siteId: "12345", transactionId: "amber-postback", messageTypeId: "5" }
    post webhooks_tradedoubler_path, params: payload
    assert_response :unauthorized
    headers = { "X-Tradedoubler-Token" => "amber-postback-secret" }
    post webhooks_tradedoubler_path, params: payload.merge(siteId: "999"), headers: headers
    assert_response :forbidden
    2.times do
      post webhooks_tradedoubler_path, params: payload, headers: headers
      assert_response :ok
    end
    assert_equal 1, Shared::AffiliateConversion.where(transaction_id: "amber-postback").count
  end
end
