# frozen_string_literal: true

class User
  module TakeawayAssociations
    extend ActiveSupport::Concern

    included do
      has_many :takeaway_favorite_restaurants, class_name: "Takeaway::FavoriteRestaurant", dependent: :destroy
      has_many :takeaway_orders, class_name: "Takeaway::Order", dependent: :destroy
      has_many :takeaway_delivery_drivers, class_name: "Takeaway::DeliveryDriver", dependent: :destroy
      has_many :takeaway_reviews, class_name: "Takeaway::Review", dependent: :destroy
      # One diner's line in a group order the others are still having.
      has_many :takeaway_order_items, class_name: "Takeaway::OrderItem", dependent: :nullify
      has_many :takeaway_restaurants, class_name: "Takeaway::Restaurant", dependent: :destroy
    end
  end
end
