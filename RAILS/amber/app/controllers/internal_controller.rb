# frozen_string_literal: true

class InternalController < ApplicationController
  include Shared::InternalTokenAuth
  include Shared::BuildInfoHelper

  # What this process is running. The deploy stamp proves what a deploy
  # wrote; this says what the serving process booted — the pair an operator
  # compares when a health check and the last deploy disagree.
  def version
    render json: { app: APP_NAME, revision: app_revision, generated_at: Time.current.utc.iso8601 }
  end

  def status
    render json: {
      app: APP_NAME,
      generated_at: Time.current.utc.iso8601,
      items: Item.count,
      outfits: Outfit.count,
      users: User.count,
      wardrobe_items: wardrobe_item_count,
      master_client: Contracts::MasterClient.configured?,
    }
  end

  private

  APP_NAME = "amber"

  # WardrobeItem is not loaded in every deployment of this app.
  def wardrobe_item_count = defined?(WardrobeItem) ? WardrobeItem.count : 0
end
