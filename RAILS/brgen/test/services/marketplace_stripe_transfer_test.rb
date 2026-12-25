# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

# Stripe forgets an idempotency key after 24 hours. A payout retried later must
# find the transfer it already made, not make a second one.
class MarketplaceStripeTransferTest < ActiveSupport::TestCase
  Payout = Struct.new(:id, :order_id, :store_id, :amount_cents, :currency, keyword_init: true)

  def payout = Payout.new(id: 7, order_id: 3, store_id: 1, amount_cents: 5000, currency: "NOK")

  def with_store(&block)
    Marketplace::Payments::StripeCheckout.stub(:ensure!, true) do
      Marketplace::Store.stub(:where, ->(**) { Struct.new(:rows) { def pick(_c) = "acct_123" }.new }, &block)
    end
  end

  test "a transfer that already exists for the payout is returned, not repeated" do
    posted = false
    listed = { "data" => [ { "id" => "tr_old", "metadata" => { "payout_id" => "7" } } ] }

    with_store do
      Marketplace::Payments::StripeClient.stub(:get, listed) do
        Marketplace::Payments::StripeClient.stub(:post, ->(*, **) { posted = true; { "id" => "tr_new" } }) do
          assert_equal "tr_old", Marketplace::Payments::StripeTransfer.submit!(payout: payout)
        end
      end
    end

    refute posted, "no second transfer may be created"
  end

  test "with no transfer on file one is created" do
    with_store do
      Marketplace::Payments::StripeClient.stub(:get, { "data" => [] }) do
        Marketplace::Payments::StripeClient.stub(:post, ->(*, **) { { "id" => "tr_new" } }) do
          assert_equal "tr_new", Marketplace::Payments::StripeTransfer.submit!(payout: payout)
        end
      end
    end
  end

  test "a transfer for another payout in the same group is not mistaken for this one" do
    listed = { "data" => [ { "id" => "tr_other", "metadata" => { "payout_id" => "8" } } ] }

    with_store do
      Marketplace::Payments::StripeClient.stub(:get, listed) do
        Marketplace::Payments::StripeClient.stub(:post, ->(*, **) { { "id" => "tr_new" } }) do
          assert_equal "tr_new", Marketplace::Payments::StripeTransfer.submit!(payout: payout)
        end
      end
    end
  end
end
