# frozen_string_literal: true

class Dating::PathCrossingsController < Dating::BaseController
  before_action :require_user_session

  rate_limit to: 10, within: 5.minutes, only: :locate, name: "location_ping",
             by: -> { Current.user&.id ? "u#{Current.user.id}" : request.remote_ip }

  def index
    profile = current_dating_profile
    @location_enabled = location_discovery_allowed?(profile)
    @crossings = []
    @profiles_by_user_id = {}
    return unless @location_enabled

    city_id = profile.city_id || ActsAsTenant.current_tenant&.id
    return unless city_id

    rows = Dating::PathCrossing.where(city_id: city_id).recent
                               .for_user(Current.user.id)
                               .order(crossed_at: :desc).limit(100)
    @profiles_by_user_id = crossings_visible_to(rows)
    @crossings = rows.select { |row| @profiles_by_user_id.key?(row.other_user_id(Current.user.id)) }
  end

  def locate
    profile = current_dating_profile
    return head :forbidden unless location_discovery_allowed?(profile)

    latitude, longitude = coordinate_pair
    return render_location_invalid unless valid_coordinate?(latitude, -90..90) && valid_coordinate?(longitude, -180..180)

    Dating::PathCrossingRecorder.new(
      user: Current.user, profile: profile,
      latitude: latitude, longitude: longitude
    ).call
    head :no_content
  rescue ActionController::ParameterMissing
    render_location_invalid
  end

  private

  # Location discovery needs a visible, verified profile that opted in; the ping
  # and the list share the gate so a listing cannot outrun its own recorder.
  def location_discovery_allowed?(profile)
    profile&.visible? && profile.location_discovery_enabled? && profile.verified_at.present?
  end

  def coordinate_pair
    location = params.require(:location).permit(:latitude, :longitude)
    [ Float(location[:latitude], exception: false), Float(location[:longitude], exception: false) ]
  end

  # The profiles behind the crossings, minus anyone either side has blocked.
  def crossings_visible_to(rows)
    other_ids = rows.map { |row| row.other_user_id(Current.user.id) }.uniq
    candidates = Dating::Profile.visible.verified.with_photos.joins(:user)
      .where(user_id: other_ids, location_discovery_enabled: true)
      .where.not(user_id: Block.counterparts_for(Current.user))
      .includes(:user, :neighborhood, photos_attachments: :blob)
    candidates.index_by(&:user_id)
  end

  def render_location_invalid
    render json: { error: t("dating.location_invalid") }, status: :unprocessable_entity
  end

  def valid_coordinate?(value, range)
    value.present? && value.finite? && range.cover?(value)
  end
end
