# frozen_string_literal: true

# One basket, one payment, one delivery address, many orders.
#
# The per-listing Marketplace::Order stays exactly what it was — an offer,
# which is the right shape for a bike from a stranger. This sits above them so
# that buying four things from a shop is one card charge and one address rather
# than four of each.
class Marketplace::Checkout < ApplicationRecord
  include Shared::Notifiable

  # One charge is in one currency; a cart that mixes them is refused, never converted.
  class MixedCurrencyError < ArgumentError; end

  STATUSES = %w[open pending_payment paid cancelled].freeze

  belongs_to :user
  belongs_to :marketplace_address, class_name: "Marketplace::Address", optional: true
  has_many :orders, class_name: "Marketplace::Order",
           foreign_key: :marketplace_checkout_id, dependent: :nullify, inverse_of: :checkout

  validates :status, inclusion: { in: STATUSES }

  scope :open_baskets, -> { where(status: "open") }

  ABANDONED_CART_AFTER = 4.hours

  def abandoned_cart_reminder_due?(now: Time.current)
    status == "open" &&
      abandoned_cart_reminded_at.blank? &&
      created_at <= now - ABANDONED_CART_AFTER &&
      updated_at <= now - ABANDONED_CART_AFTER &&
      Marketplace::Order.where(marketplace_checkout_id: id).exists?
  end

  # ApplicationRecord is strict_loading by default and a checkout is usually
  # found by id — from a controller, a PSP webhook, a job — with nothing
  # preloaded, so every read of `orders` here raised. Same shape as
  # Shared::StrictSafeAssociations, which only covers belongs_to.
  def order_lines
    return orders if association(:orders).loaded?

    Marketplace::Order.strict_loading(false).where(marketplace_checkout_id: id)
  end

  # A basket owns its membership and total. The controller chooses the address
  # and payment lane; construction is one transaction irrespective of caller.
  def self.create_from_cart!(buyer:, address:, orders:)
    rows = orders.to_a
    raise ArgumentError, "empty or foreign cart" if rows.empty? || rows.any? { |order| order.buyer_id != buyer.id }
    raise ArgumentError, "foreign delivery address" unless address && address.user_id == buyer.id
    raise MixedCurrencyError, "cart holds more than one currency" if rows.map(&:payment_currency).uniq.size > 1

    transaction do
      checkout = buyer.marketplace_checkouts.create!(
        marketplace_address: address,
        currency: rows.first.payment_currency,
      )
      rows.each do |order|
        first_checkout = order.marketplace_checkout_id.blank?
        order.update!(marketplace_checkout_id: checkout.id)
        next unless first_checkout

        listing = Marketplace::Listing.strict_loading(false).find_by(id: order.listing_id)
        listing&.record_activity!(
          "MarketplaceCartAdded",
          actor: buyer,
          source_vertical: "marketplace",
          visibility: "private",
          metadata: { checkout_id: checkout.id },
        )
      end
      checkout.recalculate!
      checkout
    end
  end

  # Recomputed rather than accumulated. A price can change between adding to the
  # basket and paying, and a total that was summed once is a total that is
  # eventually wrong.
  def recalculate!
    update!(total_cents: order_lines.sum(&:total_cents))
  end

  def payable? = status.in?(%w[open pending_payment]) && order_lines.any?

  # A basket already sent to the PSP is payable (webhook) but not startable.
  def startable?
    status == "open" && self.class.inventory_available_for?(order_lines.includes(:listing, :variant))
  end

  # Individual cart lines can each fit stock while their combined quantities
  # do not. Check the exact inventory unit before any PSP is contacted.
  def self.inventory_available_for?(orders)
    rows = orders.to_a
    return false if rows.empty? || !rows.all?(&:startable?)

    rows.group_by { |order| [ order.listing_id, order.variant_id ] }.values.all? do |lines|
      lines.first.quantity_available?(lines.sum(&:quantity))
    end
  end

  def total_display = Shared::MoneyDisplay.format(total_cents, currency)

  # The payable interface the payment services read. A basket has no single
  # listing, which is exactly why they stopped reading one.
  def payment_currency = currency.presence || "NOK"

  def payment_description
    titles = order_lines.includes(:listing).map { |order| order.listing.title }
    return titles.first.to_s if titles.one?

    # Shown to the buyer in the Vipps app and on Stripe's page, so in their language.
    I18n.t("marketplace.payment_description_more", first: titles.first, count: titles.size - 1)
  end

  def mark_payment_pending!(provider:, reference:)
    with_lock do
      raise "checkout is not payable" unless payable?

      update!(status: "pending_payment", payment_provider: provider, payment_reference: reference)
      order_lines.each { |order| order.mark_payment_pending!(provider: provider, reference: reference) }
    end
  end

  # One payment clears every order in the basket. Done in a transaction because
  # a half-paid basket — some orders paid, some not, one card charged — is the
  # state nobody has a way to resolve.
  def authorize_payment!(transaction_id:)
    with_lock do
      return self if status == "paid"

      update!(
        payment_provider: "dintero",
        dintero_transaction_id: transaction_id,
        status: "pending_payment"
      )
      order_lines.each do |order|
        order.authorize_payment!(transaction_id: transaction_id)
      end
    end
  end

  # Reopens the basket so the buyer can pay again. Vipps calls this too, for a
  # payment the buyer aborted or let expire, so the provider is the caller's.
  def fail_payment!(transaction_id: nil, provider: "dintero")
    with_lock do
      return self if status == "paid" || order_lines.any? { |order| order.authorized_by_another?(transaction_id) }

      update!(
        payment_provider: provider,
        dintero_transaction_id: transaction_id.presence || dintero_transaction_id,
        status: "open"
      )
      order_lines.each { |order| order.fail_payment!(transaction_id:, provider:) }
    end
  end

  def sync_payment_status!
    return unless order_lines.any?

    if order_lines.all? { |order| order.payment_status == "paid" }
      update!(
        status: "paid",
        paid_at: Time.current,
        payment_reference: payment_reference
      )
    else
      update!(status: "pending_payment")
    end
  end

  def mark_paid!(reference: payment_reference)
    with_lock do
      return self if status == "paid"

      update!(status: "paid", paid_at: Time.current, payment_reference: reference.presence || payment_reference)
      order_lines.each { |order| order.mark_paid!(reference: reference) }
    end
    self
  end

  # One line sold out between the basket and the payment, and the payment has
  # been given back whole. The lines return to the cart, where the sold-out one
  # says so and the rest can be paid for.
  def sold_out_refunded!
    lines = order_lines.to_a
    gone = lines.find { |order| !order.quantity_available? } || lines.first
    transaction do
      update!(status: "cancelled")
      lines.each { |order| order.update!(payment_status: "failed", payment_reference: nil, marketplace_checkout_id: nil) }
    end
    gone.notify_sold_out(strict_safe(:user))
  end

  # A basket spanning three sellers is three deliveries, and each seller only
  # ever sees their own line. Grouping here rather than in the view because the
  # notification and the seller dashboard need the same split.
  def orders_by_seller
    order_lines.includes(listing: :user).group_by { |order| order.listing.user_id }
  end
end
