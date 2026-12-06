# frozen_string_literal: true

class OutfitsController < ApplicationController
  include Shared::LiveSearchable
  include WardrobeGuards

  before_action :require_real_user
  before_action :set_outfit, only: %i[show edit update destroy like reorder share wear]
  # reorder mutates outfit_items, so it needs the owner check like the rest.
  before_action :authorize!, only: %i[edit update destroy share wear reorder]
  # show and like check viewability, not ownership: liking another wardrobe's
  # outfit is legitimate, reading a private one is not.
  before_action :authorize_view!, only: %i[show like]

  def index
    scope = Current.user.outfits.with_images_for_display.order(created_at: :desc)
    if live_search_query.present?
      scope = apply_live_search(scope, columns: %w[name season category occasion], vertical: "outfits")
      item_ids = Current.user.items.where("title LIKE ?", "%#{ActiveRecord::Base.sanitize_sql_like(live_search_query)}%").pluck(:id)
      scope = scope.joins(:outfit_items).where(outfit_items: { item_id: item_ids }).distinct if item_ids.any?
    end
    @pagy, @outfits = pagy(scope)
    @weather = Weather.today
    @default_weather = weather_prompt(@weather)
    finish_live_search(partial: "outfits/live_search_results")
  end

  # Mix & Match Magic. Each zone is ordered by TasteRanker rather than by
  # insertion, so the first garment a carousel shows is the one this wardrobe's
  # behaviour says the owner reaches for — that is the "ever-evolving knowledge
  # of your taste" the feature is named for.
  def dressing_room
    # in_rotation, not active_wardrobe: a garment released to the declutter box
    # must not keep riding round the carousels.
    base = Current.user.items.in_rotation
    ranker = TasteRanker.new(Current.user)
    @zones = Amber::DressingRoom.zones_for(base, ranker: ranker)
    @taste_reasons = @zones.values.flatten.to_h { |item| [ item.id, ranker.explain(item) ] }
  end

  # Save the four garments the carousels are currently showing.
  def save_look
    ids = Array(params[:item_ids]).map(&:to_i).uniq.reject(&:zero?)
    items = Current.user.items.where(id: ids).to_a
    return redirect_to(dressing_room_outfits_path, alert: t("flash.pick_a_garment_first")) if items.empty?

    outfit = Current.user.outfits.build(
      name: params[:name].presence || default_look_name(items),
      season: season_from_month,
      occasion: params[:occasion].presence
    )
    # Position head-to-toe so the saved outfit reads in the same order as the
    # dressing room's zone rows.
    zone_order = Amber::DressingRoom::ZONES.keys.each_with_index.to_h
    items.sort_by { |item| [ zone_order.fetch(zone_for(item), zone_order.size), item.id ] }
         .each_with_index { |item, index| outfit.outfit_items.build(item: item, position: index) }

    if outfit.save
      publish_outfit_event("outfit.created", outfit)
      redirect_to outfit, notice: t("flash.look_saved")
    else
      redirect_to dressing_room_outfits_path, alert: outfit.errors.full_messages.to_sentence
    end
  end

  def generate
    weather = params[:weather].presence || weather_prompt(Weather.today)
    outfit = OutfitGeneration.new(Current.user).generate!(
      weather: weather,
      season: params[:season].presence || season_from_month,
      occasion: params[:occasion]
    )
    outfit ? redirect_to(outfit, notice: t("flash.outfit_generated")) : redirect_to(outfits_path, alert: t("flash.add_items_before_generating"))
  end

  def show
    record_outfit_activity("AmberOutfitViewed")
  end

  def new
    @outfit = Current.user.outfits.build
    @outfit.outfit_items.build if @outfit.outfit_items.empty?
  end

  def create
    @outfit = Current.user.outfits.build(outfit_params)
    if @outfit.save
      publish_outfit_event("outfit.created")
      redirect_to(@outfit, notice: t("flash.outfit_created"))
    else
      render(:new, status: :unprocessable_entity)
    end
  end

  def edit
    @outfit.outfit_items.build if @outfit.outfit_items.empty?
  end

  def update
    return render(:edit, status: :unprocessable_entity) unless @outfit.update(outfit_params)

    publish_outfit_event("outfit.updated")
    redirect_to(@outfit, notice: t("flash.updated"))
  end

  def destroy
    record_outfit_activity("AmberOutfitRemoved")
    @outfit.destroy
    redirect_to outfits_path, notice: t("flash.outfit_deleted")
  end

  def like
    @outfit.like!(Current.user)
    record_outfit_activity("AmberOutfitLiked")
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: [
          turbo_stream.replace(helpers.dom_id(@outfit, :like), partial: "outfits/like_button", locals: { outfit: @outfit }),
          turbo_stream.replace(helpers.dom_id(@outfit, :likes), partial: "outfits/likes_tag", locals: { outfit: @outfit })
        ]
      end
      format.html { redirect_to @outfit }
    end
  end

  def share
    body = "Outfit: #{@outfit.name}\n\nItems:\n#{@outfit.items.map { |i| "- #{i.title}" }.join("\n")}"
    post = Current.user.posts.build(body: body, outfit_id: @outfit.id)
    if post.save
      record_outfit_activity("AmberOutfitShared")
      redirect_to post, notice: t("flash.outfit_shared_to_brgen")
    else
      redirect_to @outfit, alert: t("flash.outfit_share_failed", errors: post.errors.full_messages.to_sentence)
    end
  end

  def wear
    @outfit.touch
    record_outfit_activity("AmberOutfitWorn")
    redirect_to @outfit, notice: t("flash.marked_as_worn_again")
  end

  def reorder
    positions = params.require(:positions)
    positions.each_with_index do |item_id, index|
      @outfit.outfit_items.where(item_id: item_id).update_all(position: index)
    end
    record_outfit_activity("AmberOutfitReordered")
    head :ok
  end

  private

  def set_outfit
    # privacy_setting is preloaded because authorize_view! consults it via
    # WardrobeVisibilityPolicy; User is strict_loading, so a lazy load raises.
    # items is preloaded for Outfit#total_wears, which sums in Ruby.
    @outfit = Outfit.includes(:items, user: :privacy_setting).find(params[:id])
  end

  def authorize!
    require_wardrobe_owner!(@outfit, outfits_path)
  end

  def authorize_view!
    require_wardrobe_view!(@outfit, outfits_path)
  end

  def record_outfit_activity(action)
    @outfit.record_activity!(action, source_vertical: "amber")
  end

  def publish_outfit_event(action, subject = @outfit)
    return unless defined?(Shared::DomainEvent)

    Shared::DomainEvent.record!(actor: Current.user, action: action, subject: subject, source_vertical: "amber")
  end

  def outfit_params
    params.require(:outfit).permit(:name, :description, :category, :season, :occasion, outfit_items_attributes: %i[id item_id position _destroy])
  end

  def zone_for(item)
    Amber::DressingRoom::ZONES.find { |_zone, categories| categories.include?(item.category) }&.first
  end

  def default_look_name(items)
    lead = items.find { |item| item.category.in?(%w[Tops Dresses Outerwear]) } || items.first
    color = lead.color.presence
    color = nil if color&.start_with?("#")
    [ color, lead.title, "look" ].compact.join(" ")
  end

  def weather_prompt(weather)
    return nil unless weather.is_a?(Hash)

    parts = [ weather[:description], weather[:temp] ? "#{weather[:temp].round}°C" : nil ].compact
    parts.join(", ").presence
  end

  def season_from_month
    m = Time.current.month
    case m
    when 3..5 then "Spring"
    when 6..8 then "Summer"
    when 9..11 then "Autumn"
    else "Winter"
    end
  end
end
