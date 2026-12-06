# frozen_string_literal: true

class Courier::RunsController < ApplicationController
  before_action -> { require_role!(:courier) }

  # Two lists (APP_SPEC §7): ready for pickup + on the way, with address,
  # total and the pickup/deliver buttons.
  def show
    @ready_orders = runs_in("ready")
    @on_the_way_orders = runs_in("picked_up")
  end

  # ready → picked_up: the bag goes in the courier bag (APP_SPEC §4).
  def pickup
    Order.find(params[:id]).pickup!
    redirect_to courier_runs_path, notice: t("courier.picked_up")
  rescue Order::InvalidTransition, ActiveRecord::RecordInvalid
    redirect_to courier_runs_path, alert: t("courier.cannot_pickup")
  end

  # picked_up → delivered — this also awards the Sahtein stamp (Order#deliver!).
  def deliver
    Order.find(params[:id]).deliver!
    redirect_to courier_runs_path, notice: t("courier.delivered")
  rescue Order::InvalidTransition, ActiveRecord::RecordInvalid
    redirect_to courier_runs_path, alert: t("courier.cannot_deliver")
  end

  private

  # Oldest first, lines eager-loaded for the address and total in the list.
  def runs_in(state)
    Order.for_state(state).includes(:order_items).order(:placed_at, :id)
  end
end
