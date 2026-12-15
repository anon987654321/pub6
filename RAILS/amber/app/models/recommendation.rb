# frozen_string_literal: true

class Recommendation < ApplicationRecord
  belongs_to :user
  belongs_to :item, optional: true
  belongs_to :outfit, optional: true

  validates :kind, :reason, presence: true
  validates :score, numericality: true, allow_nil: true

  enum :kind, {
    outfit: "outfit",
    declutter: "declutter",
    purchase_gap: "purchase_gap",
    repair: "repair",
    resale: "resale",
    packing: "packing",
  }

  scope :active, -> { where(dismissed_at: nil) }
  scope :recent, -> { order(created_at: :desc) }

  # A job writes its reason in the site's language; the key it stores beside it
  # says the same to a reader who uses another.
  def text
    key = metadata.to_h["reason_key"]
    key ? I18n.t(key, title: metadata["title"], default: reason) : reason
  end
end
