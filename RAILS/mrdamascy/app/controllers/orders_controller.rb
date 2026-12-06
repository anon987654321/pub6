# frozen_string_literal: true

class OrdersController < ApplicationController
  before_action :set_order, only: :show
  # Tips are switched by config.x.tips; off means the endpoint does not exist.
  before_action -> { head :not_found unless Rails.configuration.x.tips }, only: :tip
  before_action :set_tracked_order, only: %i[track status tip]

  # A tracking tab polls six times a minute; counted per order, not per IP,
  # so customers behind one mobile carrier address never share a budget.
  rate_limit to: 30, within: 1.minute, only: :status, name: "track_status", by: -> { params[:token].to_s }

  def index
    return redirect_to(new_session_path, notice: t("auth.sign_in_first")) unless current_user

    @orders = current_user.orders.recent
  end

  def show
  end

  # Public live tracking by unguessable token (APP_SPEC §6). The customer
  # arrives straight from the PSP (Vipps app or Stripe hosted Checkout), so
  # the load syncs payment and "paid" becomes true without a refresh; the
  # gateway dispatch picks the client for the order's payment lane. Timeline,
  # ETA, poll feed, tip chips and the review form are the view's.
  def track
    PaymentGateway.sync!(@order)
    @review = @order.review || @order.build_review
  end

  # Polled by the track Stimulus controller every 10 s (APP_SPEC §8), and the
  # reconciliation heartbeat when the webhook was missed.
  def status
    PaymentGateway.sync!(@order)
    @order.reload
    render json: { state: @order.state, eta: @order.eta_minutes,
                   payment_state: @order.payment_state,
                   updated_at: @order.updated_at&.iso8601 }
  end

  # Tip chips on the tracking page (0/20/40 kr). Only a delivered order takes
  # one, and only once (Order#add_tip!), so a refused tip says so instead of
  # thanking.
  def tip
    amount = tip_ore_param
    @order.add_tip!(amount) if amount.positive?

    redirect_to track_path(@order.tracking_token), notice: amount.positive? ? t("flash.tip_thanks") : t("orders.thanks")
  rescue Order::InvalidTransition
    redirect_to track_path(@order.tracking_token), alert: t("orders.tip_refused")
  end

  private

  def set_order
    return redirect_to(new_session_path, notice: t("auth.sign_in_first")) unless current_user

    @order = current_user.orders.find(params[:id])
  end

  # The tracking token is the customer's private handle on the order; the
  # public pages and the tip post all resolve it the same way.
  def set_tracked_order
    @order = Order.find_by!(tracking_token: params[:token].to_s)
  end

  # Accepts øre (tip_ore) or kroner (tip) — the view picks one; sane cap.
  def tip_ore_param
    ore = params[:tip_ore].present? ? params[:tip_ore].to_i : params[:tip].to_i * 100
    ore.clamp(0, 100_000)
  end
end
