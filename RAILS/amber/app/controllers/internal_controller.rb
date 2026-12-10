# frozen_string_literal: true

class InternalController < ApplicationController
  include Shared::InternalStatus

  def status
    render json: internal_status_metadata.merge(
      items: Item.count,
      outfits: Outfit.count,
      users: User.count,
      wardrobe_items: (defined?(WardrobeItem) ? WardrobeItem.count : 0),
      master_client: Contracts::MasterClient.configured?,
    )
  end

  private

  def internal_app_name = "amber"
end
