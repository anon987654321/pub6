# frozen_string_literal: true

module Marketplace
  class UpdateSellerScoresJob < ApplicationJob
    queue_as :default

    def perform
      # Deliberately city-agnostic: a background sweep has no tenant, and a
      # seller's score must be fresh on every city domain, so the unscoped
      # read names the boundary this job crosses on purpose.
      Marketplace::Store.unscoped.find_each do |store|
        Marketplace::SellerScoreCalculator.new(store).apply!
      end

      User.unscoped.joins(:marketplace_listings)
        .where(marketplace_listings: { store_id: nil })
        .distinct.find_each do |user|
          Marketplace::SellerScoreCalculator.new(user).apply!
        end
    end
  end
end
