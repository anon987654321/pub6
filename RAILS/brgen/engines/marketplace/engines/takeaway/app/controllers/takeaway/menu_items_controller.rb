# frozen_string_literal: true

class Takeaway::MenuItemsController < Takeaway::BaseController
  before_action :require_real_user
  before_action :set_restaurant

  def create
    attributes = item_params.to_h.symbolize_keys
    attributes[:allergens] = Takeaway::MenuItem.allergens_from(params.fetch(:takeaway_menu_item, {}))
    category_name = attributes.delete(:menu_category_name).to_s.strip
    @item = @restaurant.menu_items.build(attributes)

    saved = ActiveRecord::Base.transaction do
      if category_name.present?
        category = menu_category_named(category_name)
        unless category.save
          @item.errors.add(:base, category.errors.full_messages.to_sentence)
          raise ActiveRecord::Rollback
        end
        @item.menu_category = category
      end
      raise ActiveRecord::Rollback unless @item.save

      true
    end

    saved ?
      redirect_to(restaurant_path(@restaurant), notice: t("flash.takeaway.menu_item_added")) :
      redirect_to(restaurant_path(@restaurant), alert: @item.errors.full_messages.to_sentence)
  end

  # The kitchen corrects a dish: its name, price and text from one form, what it
  # contains from the other. A form without the allergen boxes leaves them be,
  # or a new price would take the statement off the dish.
  def update
    item = @restaurant.menu_items.find(params[:id])
    submitted = params.fetch(:takeaway_menu_item, {})
    allergens_only = submitted.key?(:allergens_stated)
    attributes = allergens_only ? { allergens: Takeaway::MenuItem.allergens_from(submitted) } : item_params.except(:menu_category_name, :photo)
    if item.update(attributes)
      notice = t(allergens_only ? "flash.takeaway.allergens_saved" : "flash.takeaway.menu_item_saved")
      redirect_to restaurant_path(@restaurant, anchor: "menu"), notice:
    else
      problems = item.errors.full_messages
      redirect_to restaurant_path(@restaurant, anchor: "menu"), alert: problems.to_sentence
    end
  end

  def destroy
    item = @restaurant.menu_items.find(params[:id])
    if Takeaway::OrderItem.exists?(menu_item_id: item.id)
      item.update!(available: false)
      redirect_to restaurant_path(@restaurant), notice: t("takeaway.menu_item_archived")
    else
      item.destroy!
      redirect_to restaurant_path(@restaurant)
    end
  rescue ActiveRecord::InvalidForeignKey
    # An order may have arrived between the reference check and deletion.
    item.update!(available: false)
    redirect_to restaurant_path(@restaurant), notice: t("takeaway.menu_item_archived")
  end

  private

  # Case-insensitive, so "middag" lands in "Middag". A new section takes the
  # typed name: first_or_initialize cannot copy it out of the string condition.
  def menu_category_named(name)
    same_name = @restaurant.menu_categories.where("LOWER(name) = ?", name.downcase)
    same_name.first_or_initialize(name:)
  end

  def set_restaurant = (@restaurant = find_by_slug_or_id(Current.user.takeaway_restaurants, params[:restaurant_id]))
  def item_params = params.expect(takeaway_menu_item: [ :name, :description, :price_kroner, :price_cents, :available, :vegetarian, :vegan, :photo, :menu_category_name ])
end
