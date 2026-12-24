# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

module Payments
  # The poller is the truth: a webhook may wake it early, and it asks the API
  # until the payment names a terminal state.
  class PollVippsPaymentJobTest < ActiveSupport::TestCase
    include ActiveJob::TestHelper

    def setup
      @buyer = User.create!(email_address: "poll-#{SecureRandom.hex(4)}@example.no", password: "password123")
      @seller = User.create!(email_address: "p-#{SecureRandom.hex(4)}@example.no", password: "password123")
      @post = @seller.posts.create!(body: "locked", price_minor: 4900, currency: "NOK")
      @payment = VippsPayment.create!(user: @buyer, reference: "ref-poll", amount_minor: 4900,
                                      idempotency_key: "k-poll", purchasable: @post)
    end

    test "an unknown payment id is nobody's problem" do
      assert_nothing_raised { PollVippsPaymentJob.perform_now(-1) }
    end

    test "a settled payment is never re-polled" do
      @payment.update!(state: "CAPTURED")

      assert_no_enqueued_jobs do
        VippsAdapter.stub(:payment_state, ->(reference:) { flunk("must not ask") }) do
          PollVippsPaymentJob.perform_now(@payment.id)
        end
      end
    end

    test "an authorized payment is captured and opens what it paid for" do
      states = %w[AUTHORIZED CAPTURED]
      captured = []
      VippsAdapter.stub(:payment_state, ->(reference:) { { "state" => states.shift } }) do
        VippsAdapter.stub(:capture, ->(reference:, amount_minor:) { captured << [ reference, amount_minor ] }) do
          2.times { PollVippsPaymentJob.perform_now(@payment.id) }
        end
      end

      assert_equal [ [ "ref-poll", 4900 ] ], captured
      assert @buyer.entitled_to?(@post)
      assert_equal 1, PaymentTransaction.where(reference: "ref-poll", state: "captured").count
    end

    test "a capture that cannot be booked is not settled, so the next poll books it" do
      VippsAdapter.stub(:payment_state, ->(reference:) { { "state" => "CAPTURED" } }) do
        PaymentTransaction.stub(:create!, ->(*) { raise ActiveRecord::Deadlocked }) do
          PollVippsPaymentJob.new.perform(@payment.id)
        rescue ActiveRecord::Deadlocked
          nil
        end
        assert_not_predicate @payment.reload, :settled?
        PollVippsPaymentJob.perform_now(@payment.id)
      end

      assert @buyer.entitled_to?(@post)
    end

    test "Vipps being away puts the next poll in the queue" do
      VippsAdapter.stub(:payment_state, ->(reference:) { raise VippsClient::Error, "vipps: HTTP 503 from x" }) do
        assert_enqueued_with(job: PollVippsPaymentJob) { PollVippsPaymentJob.perform_now(@payment.id) }
      end
    end

    test "a rate limit polls again and a refusal does not" do
      { "429" => 1, "408" => 1, "404" => 0 }.each do |code, polls|
        VippsAdapter.stub(:payment_state, ->(reference:) { raise VippsClient::Error, "vipps: HTTP #{code} from x" }) do
          assert_enqueued_jobs(polls) { PollVippsPaymentJob.perform_now(@payment.id) }
        end
      end
    end

    test "a webhook wake enqueues the poll for a pending payment" do
      controller = Webhooks::VippsController.new

      assert_enqueued_with(job: PollVippsPaymentJob) do
        controller.send(:accelerate_poll, { "reference" => @payment.reference })
      end
    end

    test "a webhook for a settled payment wakes nobody" do
      @payment.update!(state: "CAPTURED")

      assert_no_enqueued_jobs do
        Webhooks::VippsController.new.send(:accelerate_poll, { "reference" => @payment.reference })
      end
    end
  end
end
