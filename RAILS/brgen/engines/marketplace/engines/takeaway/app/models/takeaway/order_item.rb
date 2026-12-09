# frozen_string_literal: true

class Takeaway::OrderItem < ApplicationRecord
  belongs_to :order, class_name: "Takeaway::Order"
  belongs_to :menu_item, class_name: "Takeaway::MenuItem"
  # Whose line this is on a shared ticket. Optional: every order that predates
  # group ordering is the host's own, and backfilling a guess would be worse
  # than saying nothing.
  belongs_to :user, optional: true

  MAX_QUANTITY = 20

  before_validation :snapshot_item_name, :attribute_host, on: :create
  serialize :selected_options, coder: JSON, type: Array
  attr_readonly :item_name, :selected_options

  # Only the server-resolved catalogue supplies the price and receipt data.
  def self.attributes_for(menu_item, quantity:, option_ids: nil)
    options = menu_item.option_snapshot(option_ids)
    return unless options

    { menu_item: menu_item, quantity: quantity,
      unit_price_cents: menu_item.price_cents + options.sum { |option| option.fetch("price_cents") },
      selected_options: options }
  end

  validates :quantity, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: MAX_QUANTITY }
  validates :item_name, presence: true, on: :create
  validate :menu_item_must_be_available, on: :create

  # Older lines did not record the name. Their current menu name is only a
  # fallback; new lines never depend on a later menu edit.
  def receipt_name = item_name.presence || strict_safe(:menu_item)&.name
  def historical_name? = item_name.present?

  def subtotal_cents = unit_price_cents * quantity
  def subtotal_display = Shared::MoneyDisplay.format(subtotal_cents)

  private

  def attribute_host
    self.user_id ||= strict_safe(:order)&.user_id
  end

  def snapshot_item_name
    self.item_name = menu_item&.name
  end

  def menu_item_must_be_available
    errors.add(:menu_item, :unavailable) unless menu_item&.available_for_order?
  end
end
