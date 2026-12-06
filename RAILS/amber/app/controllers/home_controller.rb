# frozen_string_literal: true

class HomeController < ApplicationController
  include Shared::MasterGuestHome

  def index
    return render_master_guest_home!(title: "Amber") if params[:master].present? && master_guest_home?

    @looks = Amber::HomeLooks.looks_for(Current.user)
    @frontpage_posts = Post.public_feed.includes(:outfit, :item, user: :profile).limit(4)

    if authenticated?
      load_dashboard
    else
      load_demo_preview
    end
  end

  private

  def load_demo_preview
    @demo_items = Amber::DemoWardrobe.preview_items if Amber::DemoWardrobe.available?
  end

  def load_dashboard
    items = Current.user.items
    @items_count = items.count
    @worn_this_month = worn_this_month(items)
    @utilization_rate = utilization_rate(@items_count, @worn_this_month)
    @joy_count = items.joy.count
    @never_worn_count = items.never_worn.count
    @worst_cpw = worst_cost_per_wear(items)
    @aging_unworn = items.aging_unworn.limit(4)
    @recent_items = items.recent.limit(6)
    @planned_this_week = Current.user.planned_outfits.this_week.includes(:outfit)
    @weather = Weather.today
    @today_look = StyleAssistant.new(Current.user, weather: @weather).suggest
  end

  # WearLog is the wear event record; last_worn_on covers wardrobes that predate it.
  def worn_this_month(items)
    window = 30.days.ago.to_date
    logged = WearLog.where(user: Current.user, worn_on: window..).distinct.pluck(:item_id)
    dated = items.where(last_worn_on: window..).pluck(:id)
    (logged | dated).size
  end

  def utilization_rate(items_count, worn_count)
    return 0 if items_count.zero?

    (worn_count * 100.0 / items_count).round
  end

  # A raw SQL ratio, so Rails requires Arel.sql to order by it.
  def worst_cost_per_wear(items)
    items.where("price_cents > 0 AND times_worn > 0")
         .order(Arel.sql("price_cents * 1.0 / times_worn DESC, id ASC"))
         .limit(3)
         .to_a
  end
end
