# frozen_string_literal: true

# A note left at a moment in a track, written from the player.
class Playlist::TimestampedCommentsController < Playlist::BaseController
  before_action :require_user_session
  rate_limit to: 20, within: 1.minute, only: :create, name: "track_comments"

  def create
    track = Playlist::Track.find(params[:track_id])
    raise ActiveRecord::RecordNotFound unless track.playable_by?(Current.user, direct_link: true)

    comment = track.timestamped_comments.build(
      user: Current.user, body: params[:body].to_s.strip, timestamp_seconds: params[:timestamp]
    )
    if comment.save
      render json: { time: comment.timestamp_seconds.to_f, text: comment.body }, status: :created
    else
      render json: { errors: comment.errors.full_messages }, status: :unprocessable_entity
    end
  end
end
