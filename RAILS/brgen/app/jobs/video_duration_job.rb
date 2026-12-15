# frozen_string_literal: true

# How long an uploaded video runs, read off the file. Nothing wrote
# duration_seconds, so every upload showed a dash for its length, no view ever
# counted as watched through, and reported watch time had no ceiling to hold it.
class VideoDurationJob < ApplicationJob
  queue_as :bulk
  limits_concurrency to: 1, key: "tv-video-duration", duration: 10.minutes
  retry_on ActiveStorage::FileNotFoundError, wait: 30.seconds, attempts: 3

  def perform(video_id)
    video = Tv::Video.strict_loading(false).find_by(id: video_id)
    return unless video&.video_file&.attached?

    blob = video.video_file.blob
    blob.analyze unless blob.metadata.key?("duration")
    seconds = blob.metadata["duration"].to_f
    video.update_columns(duration_seconds: seconds.ceil) if seconds.positive?
  end
end
