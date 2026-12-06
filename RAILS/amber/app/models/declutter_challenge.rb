# frozen_string_literal: true

class DeclutterChallenge < ApplicationRecord
  include Shared::Reactable
  include Shared::Notifiable

  STATUSES = %w[pending completed skipped expired].freeze

  belongs_to :user
  belongs_to :item
  belongs_to :outfit, optional: true

  enum :status, STATUSES.index_by(&:itself), validate: true

  validates :due_on, presence: true

  before_validation :assign_defaults

  scope :active, -> { pending.where("due_on >= ?", Date.current) }
  scope :overdue, -> { pending.where("due_on < ?", Date.current) }

  def complete!
    transaction do
      update!(status: :completed, completed_at: Time.current)
      item.wear!(outfit:, context: "declutter_challenge")
    end
  end

  def expire!
    update!(status: :expired) if pending? && due_on < Date.current
  end

  private

  def assign_defaults
    self.user ||= item&.user
    self.status ||= :pending
    self.due_on ||= 7.days.from_now.to_date
  end
end
