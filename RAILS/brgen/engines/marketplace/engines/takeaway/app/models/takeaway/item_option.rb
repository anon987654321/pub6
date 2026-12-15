# frozen_string_literal: true

class Takeaway::ItemOption < ApplicationRecord
  include Marketplace::KronerFields
  # A sauce that costs nothing is a blank price.
  kroner_field :price_cents, blank: 0
  KINDS = %w[sauce topping extra].freeze
  belongs_to :menu_item, class_name: "Takeaway::MenuItem"

  validates :kind, inclusion: { in: KINDS }
  validates :name, presence: true, length: { maximum: 100 }
  validates :price_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  scope :available, -> { where(available: true) }

  def snapshot
    { "id" => id, "kind" => kind, "name" => name, "price_cents" => price_cents }
  end
end
