# frozen_string_literal: true

class UsersController < ApplicationController
  def show
    @user = User.publicly_visible.includes(:creator_profile, :profile, :privacy_setting).find(params[:id])
    visible = WardrobeVisibilityPolicy.new(viewer: Current.user, owner: @user).can_view_wardrobe?
    @items = visible ? recent_items : Item.none
    @outfits = visible ? recent_outfits : Outfit.none
    @posts = @user.posts.recent.limit(10).includes(:outfit, :item, user: :profile)
  end

  private

  # Each card reads its photos, so they are preloaded with the record.
  def recent_items
    @user.items.with_photos_for_display.recent.limit(12)
  end

  def recent_outfits
    @user.outfits.with_images_for_display.order(created_at: :desc).limit(6)
  end
end
