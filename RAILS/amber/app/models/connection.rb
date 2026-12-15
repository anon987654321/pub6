# frozen_string_literal: true

class Connection < ApplicationRecord
  STATUSES = %w[pending accepted blocked].freeze

  belongs_to :requester, class_name: "User"
  belongs_to :addressee, class_name: "User"

  validates :status, inclusion: { in: STATUSES }
  validates :requester_id, uniqueness: { scope: :addressee_id }
  validate :no_self_connection

  scope :accepted, -> { where(status: "accepted") }
  scope :pending, -> { where(status: "pending") }

  # Everyone on the other side of a block, whichever of the two set it.
  def self.blocked_ids(user)
    blocked = where(status: "blocked")
    blocked.where(requester_id: user.id).pluck(:addressee_id) | blocked.where(addressee_id: user.id).pluck(:requester_id)
  end

  def accept! = update!(status: "accepted")
  def block! = update!(status: "blocked")

  private

  def no_self_connection
    errors.add(:addressee, :self_connection) if requester_id == addressee_id
  end
end
