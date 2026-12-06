# frozen_string_literal: true

class WardrobeItemsController < ApplicationController
  before_action :require_real_user
  before_action :set_wardrobe_item, only: %i[show edit update destroy]
  before_action :authorize!, only: %i[show edit update destroy]

  # The garment itself lives on the item page; these actions edit the owner's
  # care record on it.
  def index
    redirect_to items_path
  end

  def analytics
    @analytics = WardrobeAnalytics.new(Current.user).summary
    # Charts are built here rather than folded into the summary: items#index
    # reads the same summary for one chip, and would otherwise pay for four
    # figures it never draws.
    @charts = WardrobeCharts.new(Current.user).figures
    @recommendations = Current.user.recommendations.active.recent.limit(12)
  end

  def organize
    @organization = ClosetOrganization.new(Current.user)
    @grouped = @organization.grouped
  end

  def timeline
    @timeline = StyleEvolution.new(Current.user).timeline
  end

  def show
    redirect_to item_path(@wardrobe_item.item)
  end

  def new
    @wardrobe_item = WardrobeItem.new
  end

  def create
    @wardrobe_item = Current.user.wardrobe_items.build(wardrobe_item_params)

    if @wardrobe_item.save
      @wardrobe_item.record_activity!("AmberWardrobeItemCreated", source_vertical: "amber")
      redirect_to item_path(@wardrobe_item.item), notice: t("flash.item_added")
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit; end

  def update
    return render :edit, status: :unprocessable_entity unless @wardrobe_item.update(wardrobe_item_params)

    @wardrobe_item.record_activity!("AmberWardrobeItemUpdated", source_vertical: "amber")
    redirect_to item_path(@wardrobe_item.item), notice: t("flash.updated")
  end

  def destroy
    @wardrobe_item.record_activity!("AmberWardrobeItemRemoved", source_vertical: "amber")
    @wardrobe_item.destroy
    redirect_to items_path, notice: t("flash.item_removed")
  end

  private

  # item is preloaded because the show template and both redirects read it, and
  # strict_loading_by_default raises on a lazy association read.
  def set_wardrobe_item
    @wardrobe_item = WardrobeItem.includes(:item).find(params[:id])
  end

  # user_id rather than user: strict_loading_by_default raises on a lazy owner
  # read, and a guard that raises is a guard that never ran.
  def authorize!
    return if Current.user && Current.user.id == @wardrobe_item.user_id

    redirect_to(items_path, alert: t("shared.flash.not_authorized"))
  end

  def wardrobe_item_params
    params.require(:wardrobe_item).permit(:item_id, :acquisition_date, :condition, :notes)
  end
end
