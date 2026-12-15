# frozen_string_literal: true

class LocationsController < ApplicationController
  rate_limit to: 30, within: 1.minute, only: :update, name: "geo_ping",
             by: -> { Current.user&.id ? "u#{Current.user.id}" : request.remote_ip }
  ALERT_RADIUS_KM = NearbyController::DEFAULT_RADIUS_KM
  # Coarsen the stored/matched position to a ~1 km grid so an exact location
  # can't be triangulated from proximity pings — ample precision for a
  # "within N km" stranger feature, and much safer than storing raw GPS.
  LOCATION_PRECISION = 2
  # How long a stationary user may go without re-announcing. Long enough that a
  # phone left on a desk stops broadcasting, short enough that someone who has
  # been sitting in a cafe is still findable.
  BROADCAST_COOLDOWN = 15.minutes

  def update
    # Soft guests are minted on every request; without a user there is nowhere
    # to store coordinates and nearby chat can never open.
    me = Current.user
    return head :unauthorized unless me

    # Float, not to_f: a missing or garbled coordinate is refused rather than
    # read as 0.0, which placed the user at 0,0.
    lat = Float(params[:latitude], exception: false)
    lng = Float(params[:longitude], exception: false)
    return head :bad_request unless lat&.between?(-90, 90) && lng&.between?(-180, 180)

    lat = lat.round(LOCATION_PRECISION)
    lng = lng.round(LOCATION_PRECISION)

    # Re-announcing costs one rendered partial and one push lookup per nearby
    # user. Measured on production 2026-08-07: ~600 queries and 7-9s per call,
    # repeatedly, which is what took brgen.no off the air — clients ping on a
    # timer whether or not anyone has moved, and the position is already
    # coarsened to a ~1 km grid, so a stationary user re-broadcast the same
    # arrival every single ping.
    #
    # Announce on arrival in a new grid square, or once a cooldown has passed so
    # a long-stationary user is still discoverable. Otherwise record the position
    # and say nothing.
    moved = me.latitude&.round(LOCATION_PRECISION) != lat ||
            me.longitude&.round(LOCATION_PRECISION) != lng
    due = me.location_updated_at.nil? || me.location_updated_at < BROADCAST_COOLDOWN.ago

    me.update_columns(latitude: lat, longitude: lng, location_updated_at: Time.current)
    announce(me, lat, lng) if moved || due
    head :ok
  end

  private

  # Tell each nearby user that I just arrived or am still near.
  def announce(me, lat, lng)
    # Near now, not once: someone who shared a position here weeks ago is not
    # here. And neither side of a block hears about the other.
    people = User.messageable.nearby(lat, lng, ALERT_RADIUS_KM)
    people = people.located_since(NearbyController::LOCATION_FRESH_FOR.ago).unblocked_with(me)
    people.each do |other|
      next if other == me
      next if other.distance_to(lat, lng).to_f > ALERT_RADIUS_KM

      # Read by them, so in their language and not the arriving person's.
      I18n.with_locale(other.reading_locale) { alert_to(other, from: me) }
    end
  end

  def alert_to(other, from:)
    Turbo::StreamsChannel.broadcast_append_to(
      "nearby_alerts_#{other.id}",
      target: "nearby-alerts",
      partial: "nearby/alert",
      locals: { handle: from.anon_handle, user_id: from.id }
    )
    Shared::Pushable.push_to(other,
      title: t("nearby.push_title"),
      body: t("nearby.push_body", handle: from.anon_handle, km: ALERT_RADIUS_KM.to_i),
      url: "/nearby")
  end
end
