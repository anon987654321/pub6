# frozen_string_literal: true

class Takeaway::ReviewsController < Takeaway::BaseController
  before_action :set_restaurant

  def create
    unless authenticated?
      redirect_to(main_app.new_session_path, alert: t("flash.takeaway.review_requires_sign_in"))
      return
    end

    user = Current.user
    # One review for each delivered order, so the next one belongs to an order
    # that has none.
    order = Takeaway::Order.awaiting_review_by(user, @restaurant).first
    unless order
      redirect_to(restaurant_path(@restaurant), alert: t("flash.takeaway.review_requires_delivery"))
      return
    end

    # note: unique(order,user) + delivered check; no mutex needed
    # law_of_demeter: direct model context here is fine for reviews
    review = @restaurant.reviews.build(review_params.merge(user: user, order: order))
    Shared::ReviewGeoStamp.apply!(review, user)

    if review.save
      @restaurant.update_rating!
      redirect_to(restaurant_path(@restaurant), notice: t("flash.takeaway.review_saved"))
    else
      redirect_to(restaurant_path(@restaurant), alert: review.errors.full_messages.to_sentence)
    end
  end

  private

  def set_restaurant
    @restaurant = find_by_slug_or_id(Takeaway::Restaurant, params[:restaurant_id])
  end

  def review_params
    params.expect(takeaway_review: [ :rating, :body ])
  end
end
