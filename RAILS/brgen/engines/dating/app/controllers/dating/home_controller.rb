# frozen_string_literal: true

class Dating::HomeController < Dating::BaseController
  before_action :require_user_session, only: :next
  before_action :open_with_splash, only: :index

  STARTED_COOKIE = :dating_started

  def index
    # Guests browse + swipe immediately. Real users with a paused/missing
    # profile are nudged to complete it; guests are never forced to sign up.
    return if authenticated? && require_completed_profile

    # ranked_for, not RANDOM(): the deck has to be stable while someone browses,
    # or a profile they just passed cannot be found again.
    @profiles = candidate_scope.ranked_for(Current.user).limit(5)
    @next_profile = @profiles.first
    current_dating_profile&.touch_activity! if authenticated?
  end

  def next
    excluded = Array(params[:exclude_user_ids]).first(20).filter_map { |value| Integer(value, exception: false) }
    @profile = candidate_scope.where.not(user_id: excluded).ranked_for(Current.user).first
    head :no_content unless @profile
  end

  private

  # Sends a signed-in reader whose profile is paused or missing to finish it, and
  # answers whether it did.
  def require_completed_profile
    profile = current_dating_profile
    return false if profile&.visible?

    redirect_to(profile ? edit_profile_path : new_profile_path)
    true
  end

  # The first screen, once: "sveip for å begynne" leads here with ?start=1,
  # which remembers the reader has begun and drops the parameter, so a reload
  # or a shared link lands on the deck rather than on the intro again.
  def open_with_splash
    if params[:start].present?
      cookies.permanent[STARTED_COOKIE] = { value: "1", httponly: true, same_site: :lax }
      redirect_to root_path
    elsif cookies[STARTED_COOKIE].blank?
      render :splash
    end
  end
end
