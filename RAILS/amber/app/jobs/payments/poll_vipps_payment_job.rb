# frozen_string_literal: true

module Payments
  # Confirms a Vipps ePayment by polling, per Vipps' own integration rule:
  # neither returnUrl nor a webhook alone is the truth. The job asks the API
  # on a short backoff until the payment settles, then either captures the
  # money fact and grants what it bought, or records the failure. AUTHORIZED
  # is not terminal - the capture follows it in the same run.
  class PollVippsPaymentJob < ApplicationJob
    queue_as :default

    MAX_ATTEMPTS = 12
    BASE_WAIT = 5.seconds
    # A refusal answers the same next time. A timeout or a rate limit does not.
    REFUSED = /HTTP 4(?!08|29)/

    def perform(payment_id, attempt: 1)
      payment = VippsPayment.includes(:user, :purchasable).find_by(id: payment_id)
      return if payment.nil? || payment.settled?

      state = Payments::VippsAdapter.payment_state(reference: payment.reference)
      apply_state(payment, state["state"].to_s)

      return if payment.settled?
      return if attempt >= MAX_ATTEMPTS

      poll_again(payment_id, attempt)
    rescue Payments::VippsClient::Error => e
      Rails.logger.warn("[vipps/poll] payment=#{payment_id} attempt=#{attempt}: #{e.message}")
      poll_again(payment_id, attempt) if attempt < MAX_ATTEMPTS && !e.message.match?(REFUSED)
    end

    private

    def poll_again(payment_id, attempt)
      self.class.set(wait: BASE_WAIT * attempt).perform_later(payment_id, attempt: attempt + 1)
    end

    def apply_state(payment, state)
      return unless VippsPayment::STATUSES.include?(state)
      return book_capture(payment) if state == VippsPayment::TERMINAL_CAPTURED

      payment.update!(state:) if payment.state != state
      # AUTHORIZED holds the money but has not moved it; amber's goods unlock
      # the moment payment lands, so the capture follows in the same run and
      # the next poll reads CAPTURED.
      Payments::VippsAdapter.capture(reference: payment.reference, amount_minor: payment.amount_minor) if
        payment.state == "AUTHORIZED"
    end

    # CAPTURED ends the polling, so it is written together with the receipt and
    # the grant: a run that fails halfway leaves the payment open for the next.
    # The conditional update lets one of two simultaneous polls through.
    def book_capture(payment)
      ApplicationRecord.transaction do
        claimed = VippsPayment.pending.where(id: payment.id)
                              .update_all(state: VippsPayment::TERMINAL_CAPTURED, updated_at: Time.current)
        next if claimed.zero?

        PaymentTransaction.create!(
          user: payment.user, rail: "vipps", reference: payment.reference,
          amount_minor: payment.amount_minor, currency: payment.currency, state: "captured",
          purchasable: payment.purchasable,
        )
        grant_purchasable(payment)
      end
      payment.reload
    end

    # What a captured charge buys, by the thing it was for: a Post's unlock,
    # a live stream's ticket. Anything else records the money fact and waits
    # for a buyer that names its own grant.
    def grant_purchasable(payment)
      subject = payment.purchasable
      return if subject.nil?

      source = subject.is_a?(LiveStream) ? "live_ticket" : "ppv"
      payment.user.grant_entitlement!(subject: subject, source:)
    end
  end
end
