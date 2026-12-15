# frozen_string_literal: true

class Takeaway::ItemOptionsController < Takeaway::BaseController
  before_action :require_real_user
  before_action :set_menu_item

  def create
    option = @item.item_options.build(params.expect(item_option: [ :kind, :name, :price_kroner, :price_cents ]))
    if option.save
      redirect_to restaurant_path(@restaurant, anchor: "menu"), notice: t("takeaway.options_saved")
    else
      redirect_to restaurant_path(@restaurant, anchor: "menu"), alert: option.errors.full_messages.to_sentence
    end
  end

  def destroy
    @item.item_options.find(params[:id]).update!(available: false)
    redirect_to restaurant_path(@restaurant, anchor: "menu"), notice: t("takeaway.options_saved")
  end

  private

  def set_menu_item
    @restaurant = find_by_slug_or_id(Current.user.takeaway_restaurants, params[:restaurant_id])
    @item = @restaurant.menu_items.find(params[:menu_item_id])
  end
end
