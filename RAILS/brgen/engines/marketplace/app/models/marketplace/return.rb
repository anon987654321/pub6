# frozen_string_literal: true

# Sending it back.
#
# Deliberately not offered on every order: the right to return a purchase
# (angrerett) is a right against a business, and a private sale between two
# people in the same city is not one. A listing with a store behind it is a
# shop's; a listing without one is somebody selling their own bike, and the
# seller is not obliged to take it back.
class Marketplace::Return < ApplicationRecord
  include Shared::Notifiable
  include Shared::StrictSafeAssociations

  # requested -> approved|refused, approved -> received. Money is a fourth thing
  # (refunded_at): the selected payment provider confirms it, or the row stays
  # pending. Dintero, Stripe and Vipps refund; any other provider stays pending.
  STATUSES = %w[requested approved refused received].freeze
  # Fourteen days from delivery, which is the statutory floor for a distance
  # purchase from a business in Norway.
  WINDOW = 14.days

  belongs_to :order, class_name: "Marketplace::Order"
  belongs_to :resolved_by, class_name: "User", optional: true

  validates :status, inclusion: { in: STATUSES }
  validates :reason, presence: true, length: { maximum: 1_000 }
  validate :one_open_return_per_order, on: :create

  scope :open_returns, -> { where(status: %w[requested approved]) }
  # The goods are back and no provider has taken the refund. Old enough that the
  # request which received the parcel is not still sending it.
  scope :refund_owed, lambda {
    joins(:order).where(status: "received", refunded_at: nil, refund_reference: nil, resolved_at: ..10.minutes.ago)
                 .where(marketplace_orders: { payment_status: "paid", payment_provider: %w[dintero stripe vipps] })
  }

  def open? = status.in?(%w[requested approved])
  def refunded? = refunded_at.present?

  def approve!(by:, note: nil)
    return false unless resolve!("approved", by: by, note: note)
    deliver_notification(order_buyer, title: -> { I18n.t("marketplace.return_approved_title") },
                                      body: -> { note.presence || I18n.t("marketplace.return_approved_body") },
                                      source: self, kind: "order")
  end

  def refuse!(by:, note: nil)
    return false unless resolve!("refused", by: by, note: note)
    deliver_notification(order_buyer, title: -> { I18n.t("marketplace.return_refused_title") },
                                      body: -> { note.presence || I18n.t("marketplace.return_refused_body") },
                                      source: self, kind: "order")
  end

  # The seller has the item back. Stock returns here and not on approval: an
  # approved return that never arrives would otherwise put a thing back on the
  # shelf that is still in the post.
  def receive!(by:)
    transitioned = false
    with_lock do
      return false if status == "refused"
      unless status == "received"
        update!(status: "received", resolved_by: by, resolved_at: Time.current)
        order_record&.restock_returned!
        transitioned = true
      end
    end
    return self unless transitioned

    record_listing_commerce_event
    record_listing_event("return", user: order_buyer, metadata: { order_id: order_record&.id, return_id: id })
    refund_after_receive!
    deliver_notification(order_buyer, title: -> { I18n.t("marketplace.return_received_title") },
                                      body: -> { refunded? ? I18n.t("marketplace.return_refunded_body") : I18n.t("marketplace.return_refund_pending") },
                                      source: self, kind: "order")
  end

  # Asked again after a refusal or a timeout. Each provider's key is the
  # order's or the return's, so a refund that did land is not sent twice.
  def retry_refund!
    refund_after_receive!
    return unless refunded?

    deliver_notification(order_buyer, title: -> { I18n.t("marketplace.return_received_title") },
                                      body: -> { I18n.t("marketplace.return_refunded_body") }, source: self, kind: "order")
  end

  private

  def resolve!(status, by:, note:)
    with_lock do
      return false unless self.status == "requested"

      update!(status: status, resolved_by: by, resolved_at: Time.current, resolution_note: note.presence)
    end
  end

  def order_record = strict_safe(:order)
  def order_buyer = User.find_by(id: strict_safe_attribute(:order, :buyer_id))

  def refund_after_receive!
    order = order_record
    return if order.nil? || refunded?

    payout = Marketplace::Payout.find_by(order_id: order.id)
    payout&.clawback_or_void!
    case order.payment_provider
    when "dintero"
      Marketplace::Payments::DinteroCheckout.refund!(order: order)
      # Taken, not yet confirmed: the webhook sets refunded_at and the real
      # reference, and may have done so already.
      self.class.where(id:, refunded_at: nil).update_all(refund_reference: "submitted", updated_at: Time.current)
    when "stripe"
      id = Marketplace::Payments::StripeRefund.submit!(order: order)
      update!(refunded_at: Time.current, refund_reference: id)
      order.update!(payment_status: "refunded")
    when "vipps"
      # The parcel went and came back inside one sweep: take the line's money
      # first, or the refund would come out of another shop's share.
      Marketplace::Payments::VippsCapture.submit!(order: order) if order.marketplace_checkout_id && order.payment_captured_at.nil?
      # One key per return: a retried receive cannot refund the parcel twice.
      key = "brgen-return-#{self.id}-refund"
      psp_reference = Marketplace::Payments::VippsRefund.submit!(order: order, idempotency_key: key)
      update!(refunded_at: Time.current, refund_reference: psp_reference)
      order.update!(payment_status: "refunded")
    end
  rescue Marketplace::Payments::NotConfigured
    nil
  rescue StandardError => error
    Rails.logger.warn("marketplace refund held: #{error.class}: #{error.message}")
    record_refund_failure!
    nil
  end

  # The money is still owed, so the return stays in refund_owed and the job
  # retries. The count is what lets the failure digest name a stuck refund.
  def record_refund_failure!
    update_columns(refund_failed_attempts: refund_failed_attempts.to_i + 1,
                   refund_failed_at: Time.current, updated_at: Time.current)
  end

  def record_listing_event(type, user:, metadata:)
    order = order_record
    return unless order

    listing = Marketplace::Listing.strict_loading(false).find_by(id: order.listing_id)
    listing&.record_event!(type, user:, metadata:)
  end

  def record_listing_commerce_event
    order = order_record
    return unless order

    listing = Marketplace::Listing.strict_loading(false).find_by(id: order.listing_id)
    return unless listing

    listing.record_activity!(
      "MarketplaceReturnReceived",
      actor: order_buyer,
      source_vertical: "marketplace",
      visibility: "private",
      metadata: { order_id: order.id, return_id: id }
    )
  end

  def one_open_return_per_order
    return if order_id.blank?

    errors.add(:base, :already_open) if self.class.open_returns.where(order_id: order_id).exists?
  end
end
