# frozen_string_literal: true

class Marketplace::CartsController < Marketplace::BaseController
  before_action :require_user_session

  def show
    load_cart
  end

  # Re-notify sellers for every pending cart offer (batch "send all").
  # Offers are already created on add-to-cart; this is explicit bulk ping.
  def send_offers
    load_cart
    if @cart_items.empty?
      redirect_to cart_path, alert: t("flash.marketplace.cart_empty")
      return
    end

    redirect_to cart_path,
                notice: t("flash.marketplace.offers_sent", count: notify_pending_offers)
  end

  private

  def notify_pending_offers
    sent = 0
    @cart_items.find_each do |order|
      next unless order.status == "pending"

      order.deliver_notification(
        order.seller,
        title: -> { I18n.t("marketplace.order_notification.offer_reminder") },
        body: lambda do
          I18n.t(
            "marketplace.order_notification.offer_reminder_body",
            buyer: Current.user.display_name,
            title: order.listing.title
          )
        end,
        source: order,
        kind: "order"
      )
      order.record_activity!(
        "MarketplaceOfferResent",
        actor: Current.user,
        source_vertical: "marketplace",
        locality: order.listing.location
      ) if order.respond_to?(:record_activity!)
      sent += 1
    end
    sent
  end

  def load_cart
    @cart_items = Current.user.marketplace_orders
                         .cart_lines
                         .includes(:variant, listing: [ :user, { photos_attachments: :blob } ])
                         .order(created_at: :desc)

    @cart_totals = @cart_items.group_by(&:payment_currency).transform_values { |orders| orders.sum(&:total_cents) }
    @stock_available = Marketplace::Checkout.inventory_available_for?(@cart_items)
    # Shown before the pay buttons, not discovered after the money has moved.
    @delivery_address = Current.user.marketplace_addresses.default_first.first
  end
end
