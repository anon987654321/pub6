# frozen_string_literal: true

# Keep the Takeaway namespace and compatibility mount while sharing slug lookup.
class Takeaway::BaseController < Shared::SluggedVerticalController
  private

  # A draft belongs to one diner and one kitchen, never to the host alone.
  def basket_key(restaurant)
    return unless Current.user&.persisted?

    "brgen:takeaway:basket:#{Current.user.id}:#{restaurant.id}"
  end
  helper_method :basket_key
end
