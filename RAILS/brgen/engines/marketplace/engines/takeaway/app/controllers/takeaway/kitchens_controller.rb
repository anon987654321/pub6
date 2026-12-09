# frozen_string_literal: true

class Takeaway::KitchensController < Takeaway::BaseController
  before_action :require_real_user
  before_action :set_restaurant
  before_action :prevent_caching

  def show
    @statuses = Takeaway::Order::STATUSES - Takeaway::Order::TERMINAL_STATUSES
    # Bound each lane independently so old orders cannot hide a new ticket.
    @lanes = @statuses.to_h do |status|
      orders = @restaurant.orders.where(status: status).order(:created_at, :id)
                          .includes(order_items: :menu_item).limit(51).to_a
      [status, orders]
    end
  end

  def advance
    order = @restaurant.orders.find(params.require(:order_id))
    unless order.transition_to!(params.require(:status))
      return redirect_to restaurant_kitchen_path(@restaurant), alert: order.errors.full_messages.to_sentence
    end

    redirect_to restaurant_kitchen_path(@restaurant), status: :see_other
  end

  def ticket
    @order = @restaurant.orders.includes(order_items: :menu_item).find(params.require(:order_id))
    render layout: false
  end

  private

  def set_restaurant
    @restaurant = find_by_slug_or_id(Current.user.takeaway_restaurants, params[:restaurant_id])
  end

  def prevent_caching
    response.headers["Cache-Control"] = "private, no-store"
  end
end
