# frozen_string_literal: true

class HomeController < ApplicationController
  include Shared::MasterGuestHome

  def index
    return render_master_guest_home!(title: "Amber") if params[:master].present? && master_guest_home?

    @frontpage_posts = Post.public_feed.with_photos_for_display.includes(:outfit, :item, user: %i[profile privacy_setting]).limit(4)

    if authenticated?
      load_member_dashboard
    else
      load_public_frontpage
    end
  end

  private

  # The shop window: no account, so no wardrobe numbers to state.
  def load_public_frontpage
    @looks = Amber::HomeLooks.looks_for
    @demo_items = Amber::DemoWardrobe.preview_items if Amber::DemoWardrobe.available?
  end

  # The signed-in front page states the reader's own wardrobe, so it is a
  # separate page rather than a variant of the public one.
  def load_member_dashboard
    @stylist_recommendation = Amber::HomeLooks.stylist_recommendation(Current.user)
    items = Current.user.items
    @items_count = items.count
    @joy_count = items.joy.count
    @never_worn_count = items.active_wardrobe.never_worn.count
    # Utilisation used to count `updated_at`, which is "touched", not "worn":
    # every media job, AI tagging pass and seasonal archive sweep bumped it, so
    # the headline stat on the front page inflated itself. WearLog is the event
    # record and nothing else writes to it; last_worn_on covers wardrobes whose
    # history predates the log.
    window = 30.days.ago.to_date..Date.current
    logged = WearLog.where(user: Current.user, item_id: items.select(:id), worn_on: window).distinct.pluck(:item_id)
    dated = items.where(last_worn_on: window).pluck(:id)
    @worn_this_month = (logged | dated).size
    @utilization_rate = @items_count > 0 ? (@worn_this_month * 100.0 / @items_count).round : 0
    # `price > 0` named a column that does not exist — Item stores price_cents
    # and `price` is a MoneyInOre reader, so every signed-in dashboard raised
    # SQLite3::SQLException: no such column: price.
    @worst_cpw = items.where("price_cents > 0 AND times_worn > 0")
                      .order(Arel.sql("price_cents * 1.0 / times_worn DESC, id ASC"))
                      .limit(3)
                      .to_a
    @aging_unworn = items.aging_unworn.limit(4)
    @recent_items = items.recent.limit(6)
    @planned_this_week = Current.user.planned_outfits.this_week.includes(:outfit)
    @weather = Weather.today
    # Weather is passed in rather than fetched again: StyleAssistant does no
    # network I/O, so the daily suggestion costs one wardrobe read.
    @today_look = StyleAssistant.new(Current.user, weather: @weather).suggest
    @looks = Amber::HomeLooks.looks_for(Current.user, suggestion: @today_look)
  end
end
