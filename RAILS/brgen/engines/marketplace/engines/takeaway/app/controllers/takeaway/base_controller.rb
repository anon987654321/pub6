# frozen_string_literal: true

# Keep the Takeaway namespace and compatibility mount while sharing slug lookup.
class Takeaway::BaseController < Shared::SluggedVerticalController
  private

  # The kitchen an owner is editing, resolved through their own restaurants so a
  # slug from another owner is out of reach. Three editors asked this the same way.
  def set_owner_restaurant
    @restaurant = find_by_slug_or_id(Current.user.takeaway_restaurants, params[:restaurant_id])
  end

  # A draft belongs to one diner and one kitchen, never to the host alone.
  def basket_key(restaurant)
    return unless Current.user&.persisted?

    "brgen:takeaway:basket:#{Current.user.id}:#{restaurant.id}"
  end
  helper_method :basket_key
end
