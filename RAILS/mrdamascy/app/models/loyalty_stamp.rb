# frozen_string_literal: true

class LoyaltyStamp < ApplicationRecord
  belongs_to :user
  belongs_to :order, optional: true
  # The order whose free wrap this stamp paid for.
  belongs_to :redeemed_order, class_name: "Order", optional: true, inverse_of: :redeemed_stamps

  # The unredeemed scope is the one the card counts; a `redeemed` scope would
  # only shadow the boolean column of the same name.
  scope :unredeemed, -> { where(redeemed: false) }
end
