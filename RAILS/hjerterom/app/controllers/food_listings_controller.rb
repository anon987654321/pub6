# frozen_string_literal: true

class FoodListingsController < ApplicationController
  include Shared::LiveSearchable

  SEARCH_COLUMNS = %w[title description city dietary_info].freeze
  DEFAULT_RADIUS_KM = 10
  RADIUS_KM_RANGE = 1..50

  allow_unauthenticated_access only: %i[index show]
  before_action :require_real_user, except: %i[index show]
  before_action :set_listing, only: %i[show edit update destroy]
  before_action :authorize_owner!, only: %i[edit update destroy]

  def index
    scope = FoodListing.available.order(created_at: :desc)
    scope = apply_live_search(scope, columns: SEARCH_COLUMNS, vertical: "food_listings")
    scope = scope.nearby(params[:lat], params[:lng], search_radius_km) if params[:lat].present? && params[:lng].present?
    @pagy, @listings = pagy(scope)
    finish_live_search(partial: "food_listings/live_search_results")
  end

  def show
    @requests = @listing.food_requests.includes(:user).order(created_at: :desc) if owner?
    @listing.record_activity!("FoodListingViewed", source_vertical: "hjerterom")
  end

  def new
    @listing = Current.user.food_listings.build
  end

  def create
    @listing = Current.user.food_listings.build(listing_params)
    if @listing.save
      Shared::DomainEvent.record!(actor: Current.user, action: "food_listing.created", subject: @listing, source_vertical: "hjerterom")
      redirect_to(@listing, notice: t("flash.food_listing_created"))
    else
      render(:new, status: :unprocessable_entity)
    end
  end

  def edit; end

  def update
    if @listing.update(listing_params)
      Shared::DomainEvent.record!(actor: Current.user, action: "food_listing.updated", subject: @listing, source_vertical: "hjerterom")
      redirect_to(@listing, notice: t("flash.updated"))
    else
      render(:edit, status: :unprocessable_entity)
    end
  end

  def destroy
    @listing.record_activity!("FoodListingRemoved", source_vertical: "hjerterom")
    @listing.destroy!
    redirect_to food_listings_path, notice: t("flash.listing_removed")
  end

  private

  def set_listing = @listing = FoodListing.find(params[:id])

  def owner? = @listing.user == Current.user

  def authorize_owner!
    redirect_to(food_listings_path, alert: t("flash.unauthorized")) unless owner?
  end

  def search_radius_km
    radius = params[:radius_km].to_f
    radius = DEFAULT_RADIUS_KM unless radius.positive?
    radius.clamp(RADIUS_KM_RANGE)
  end

  def listing_params
    params.require(:food_listing).permit(
      :title, :description, :quantity, :unit,
      :available_from, :available_until,
      :pickup_address, :city, :dietary_info
    )
  end
end
