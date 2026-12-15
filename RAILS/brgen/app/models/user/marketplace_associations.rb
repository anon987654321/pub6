# frozen_string_literal: true

class User
  module MarketplaceAssociations
    extend ActiveSupport::Concern

    included do
      has_many :marketplace_favorites, class_name: "Marketplace::ListingFavorite", dependent: :destroy
      has_many :marketplace_listings, class_name: "Marketplace::Listing", dependent: :destroy
      has_many :marketplace_stores, class_name: "Marketplace::Store", foreign_key: :owner_id, dependent: :destroy,
               inverse_of: :owner
      has_many :marketplace_orders, class_name: "Marketplace::Order", foreign_key: :buyer_id, dependent: :destroy,
               inverse_of: :buyer
      has_many :marketplace_saved_searches, class_name: "Marketplace::SavedSearch", dependent: :destroy
      # A partner is paid for the click and a seller counts the view, whoever made it.
      has_many :partner_clicks, class_name: "Partner::Click", dependent: :nullify, inverse_of: :user
      has_many :marketplace_listing_events, class_name: "Marketplace::ListingEvent", dependent: :nullify,
               inverse_of: :user
      has_many :marketplace_questions, class_name: "Marketplace::Question", dependent: :destroy, inverse_of: :user
      has_many :marketplace_answers, class_name: "Marketplace::Question", foreign_key: :answered_by_id,
               dependent: :nullify, inverse_of: :answered_by
      has_many :marketplace_reviews, class_name: "Marketplace::Review", dependent: :destroy, inverse_of: :user
      has_many :resolved_marketplace_returns, class_name: "Marketplace::Return", foreign_key: :resolved_by_id,
               dependent: :nullify, inverse_of: :resolved_by
      has_many :marketplace_addresses, class_name: "Marketplace::Address", dependent: :destroy
      has_many :marketplace_checkouts, class_name: "Marketplace::Checkout", dependent: :destroy
    end
  end
end
