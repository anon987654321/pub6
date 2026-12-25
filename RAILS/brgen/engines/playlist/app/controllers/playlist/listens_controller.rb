# frozen_string_literal: true

class Playlist::ListensController < Playlist::BaseController
  before_action :require_user_session, only: :create

  # A play count is a ranking input. Keyed by address as well as by member, so a
  # script that opens fresh guest sessions cannot lift a track's count.
  rate_limit to: 120, within: 5.minutes, only: :create, name: "listen_count",
             by: -> { request.remote_ip }

  def create
    track = Playlist::Track.find(params[:track_id])
    raise ActiveRecord::RecordNotFound unless track.playable_by?(Current.user, direct_link: true)

    render json: { ok: true, counted: Playlist::Listen.record(user: Current.user, track:) }
  end
end
