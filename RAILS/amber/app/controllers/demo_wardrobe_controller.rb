# frozen_string_literal: true

class DemoWardrobeController < ApplicationController
  allow_unauthenticated_access only: %i[index show]

  before_action :require_demo!, only: :show

  def index
    unless Amber::DemoWardrobe.available?
      @looks = Amber::HomeLooks.looks_for
      return render :looks
    end

    @demo_user = Amber::DemoWardrobe.user
    @pagy, @items = pagy(Amber::DemoWardrobe.items.with_photos_for_display.recent)
    @outfits = Amber::DemoWardrobe.outfits.with_images_for_display.limit(6)
    # Mix & Match, read-only: a guest can rotate the demo's garments with no
    # account to save a look into.
    @zones = Amber::DressingRoom.zones_for(@demo_user.items.in_rotation, ranker: TasteRanker.new(@demo_user))
  end

  def show
    @item = Amber::DemoWardrobe.items.with_photos_for_display.find(params[:id])
  end

  private

  def require_demo!
    return if Amber::DemoWardrobe.available?

    # Back to the wardrobe index, not root: a stale demo link keeps the
    # visitor in the task they were doing, with the state named in the alert.
    redirect_to demo_wardrobe_path, alert: t("flash.demo_wardrobe_unavailable")
  end
end
