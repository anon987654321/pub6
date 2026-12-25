# frozen_string_literal: true

# An order that a partner earned on, and what they are owed for it.
#
# The amount is frozen here at attribution time rather than recomputed from the
# programme on read. A merchant is free to change their rate tomorrow; what a
# partner earned yesterday is settled.
class Partner::Conversion < ApplicationRecord
  self.table_name = "partner_conversions"

  belongs_to :membership, class_name: "Partner::Membership"
  belongs_to :click, class_name: "Partner::Click", optional: true
  belongs_to :order, class_name: "Marketplace::Order"

  has_one :program, through: :membership
  has_one :partner, through: :membership, source: :user

  STATUSES = %w[pending approved rejected paid].freeze

  validates :status, inclusion: { in: STATUSES }
  validates :order_id, uniqueness: true
  validates :order_value_cents, :commission_cents,
            numericality: { greater_than_or_equal_to: 0, only_integer: true }
  validate :commission_within_order_value

  scope :payable, -> { where(status: "approved") }
  scope :ripe, ->(now = Time.current) { where(status: "pending", payable_after: ..now) }

  # Only a pending conversion moves to approved: a rejected one must not be
  # revived, and a paid one must not become payable a second time.
  def approve!
    raise ArgumentError, "only a pending conversion can be approved" unless status == "pending"

    update!(status: "approved", approved_at: Time.current)
  end

  # Money that has left cannot be rejected after the fact; a clawback is its own act.
  def reject!(reason)
    raise ArgumentError, "a paid conversion cannot be rejected" if status == "paid"

    update!(status: "rejected", rejected_reason: reason.to_s.first(200))
  end

  def mark_paid!
    raise ArgumentError, "only an approved conversion can be paid" unless status == "approved"

    update!(status: "paid", paid_at: Time.current)
  end

  # The merchant's return window has closed and nobody rejected it.
  #
  # Deliberately not a background job that pays automatically: approving means
  # money leaves, and it should be something a person or an explicit task does,
  # not something that happens because a timestamp passed.
  # An order refunded in the meantime earned nothing.
  def self.approve_ripe!(now: Time.current)
    # Settlement is deliberately city-agnostic: an affiliate conversion ripens
    # against whichever city's order took it, so the order read is unscoped.
    refunded = Marketplace::Order.unscoped.where(payment_status: "refunded").select(:id)
    ripe(now).where(order_id: refunded).find_each { |conversion| conversion.reject!("order refunded") }
    approved = 0
    ripe(now).find_each do |conversion|
      conversion.approve!
      approved += 1
    end
    approved
  end

  private

  def commission_within_order_value
    return if commission_cents.to_i <= order_value_cents.to_i

    errors.add(:commission_cents, :exceeds_order_value)
  end
end
