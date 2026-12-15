# frozen_string_literal: true

require "cgi"
require "uri"

class Playlist::Track < ApplicationRecord
  # Engine-ize Shared via rails-shared
  include Shared::MediaProcessable
  tracks_activity created: "PlaylistTrackCreated", source_vertical: "playlist"
  include Shared::Reactable
  belongs_to :user, optional: true
  has_many :playlist_tracks, class_name: "Playlist::PlaylistTrack",
           foreign_key: :playlist_track_id, dependent: :destroy, inverse_of: :track
  has_many :playlists, through: :playlist_tracks, class_name: "Playlist::Playlist"
  has_many :listens, class_name: "Playlist::Listen",
           foreign_key: :playlist_track_id, dependent: :destroy, inverse_of: :track
  has_many :timestamped_comments, class_name: "Playlist::TimestampedComment",
           foreign_key: :track_id, dependent: :destroy, inverse_of: :track
  has_many :audio_versions, class_name: "Playlist::AudioVersion",
           foreign_key: :track_id, dependent: :destroy, inverse_of: :track
  has_many :set_tracks, class_name: "Playlist::SetTrack",
           foreign_key: :playlist_track_id, dependent: :destroy, inverse_of: :track
  # A party and a sketch are somebody else's and go on without the track.
  has_many :listening_parties, class_name: "Playlist::ListeningParty",
           foreign_key: :current_track_id, dependent: :nullify, inverse_of: :current_track
  has_many :dilla_sketches, class_name: "Playlist::DillaSketch",
           foreign_key: :track_id, dependent: :nullify, inverse_of: :track
  has_one_attached :audio_file
  has_one_attached :artwork
  after_commit :enqueue_audio_analysis, on: %i[create update]
  process_media_variants :artwork, variants: {
    thumb: { resize_to_limit: [ 320, 320 ], format: :webp },
    cover: { resize_to_limit: [ 1_024, 1_024 ], format: :webp },
  }

  SOURCE_TYPES = %w[upload youtube spotify soundcloud whyp direct dilla].freeze
  PRIVACY_LEVELS = %w[private unlisted public].freeze

  validates :title, presence: true
  validates :artist, presence: true, allow_blank: true
  validates :source_type, inclusion: { in: SOURCE_TYPES }, allow_nil: true
  validates :privacy, inclusion: { in: PRIVACY_LEVELS }, allow_blank: true, if: :privacy_column?

  before_validation :default_audio_hosting_fields

  # review_held_at: reported for copyright, abuse or illegal content and
  # waiting on a moderator (ModerationWorkflow::HOLD_REASONS).
  scope :publicly_visible, lambda {
    shared = privacy_column? ? where(privacy: "public") : all
    owned = shared.where.not(user_id: nil)
    owned.joins(:user).where(review_held_at: nil, users: { deleted_at: nil, deletion_scheduled_at: nil })
  }
  scope :unexpired, -> {
    column_names.include?("expires_at") ? where("expires_at IS NULL OR expires_at > ?", Time.current) : all
  }
  scope :recent, -> { order(created_at: :desc) }

  def visible_to?(viewer)
    return true if viewer.present? && user_id == viewer.id
    return false if expired? || review_held_at.present? || !active_owner?

    privacy == "public"
  end

  def playable_by?(viewer, direct_link: false)
    return false if expired? || review_held_at.present? || !active_owner?

    visible_to?(viewer) || (direct_link && privacy == "unlisted")
  end

  def active_owner?
    return false unless user_id
    owner = association(:user).loaded? ? user : User.find_by(id: user_id)
    owner.present? && owner.deleted_at.nil? && owner.deletion_scheduled_at.nil?
  end

  def waveform_peaks
    return [] unless audio_file.attached?

    Array(audio_file.blob.metadata["playlist_waveform_v1"])
  end

  def duration_formatted
    return "—" unless duration_seconds
    min, sec = duration_seconds.divmod(60)
    "#{min}:%02d" % sec
  end

  def replace_audio!(file, actor: nil)
    transaction do
      if audio_file.attached?
        version = audio_versions.create!(user: actor, original_filename: audio_file.filename.to_s, byte_size: audio_file.byte_size)
        version.audio_file.attach(audio_file.blob)
      end

      self.audio_file = file
      self.duration_seconds = audio_file.blob.metadata["playlist_duration_seconds"]
      self.audio_replaced_at = Time.current
      save!
    end
  end

  def expired?
    has_attribute?(:expires_at) && expires_at.present? && expires_at <= Time.current
  end

  def playback_url
    return audio_file if audio_file.attached?
    source_url if source_type == "direct"
  end

  def external_embed_url
    return if audio_file.attached? || source_url.blank?

    case source_type
    when "youtube"
      youtube_embed_url
    when "spotify"
      spotify_embed_url
    when "soundcloud"
      "https://w.soundcloud.com/player/?url=#{CGI.escape(source_url)}"
    when "whyp"
      persisted_whyp_embed_url || whyp_embed_url
    end
  end

  def self.privacy_column? = column_names.include?("privacy")

  private

  def enqueue_audio_analysis
    return unless previously_new_record? || saved_change_to_audio_replaced_at? || attachment_changed_for_processing?("audio_file")

    blob_id = ActiveStorage::Attachment.where(record_type: self.class.name, record_id: id, name: "audio_file").pick(:blob_id)
    Playlist::AudioAnalysisJob.perform_later(blob_id) if blob_id
  rescue ActiveJob::EnqueueError => error
    Rails.logger.warn("playlist audio analysis enqueue failed: #{error.class}")
  end

  def privacy_column? = self.class.privacy_column?

  def default_audio_hosting_fields
    self.source_type = "upload" if source_type.blank?
    self.privacy = "private" if privacy_column? && privacy.blank?
  end

  def youtube_embed_url
    uri = URI.parse(source_url)
    # youtu.be/ID, /shorts/ID, /embed/ID and /live/ID name the clip in the path.
    id = uri.path[%r{\A/(?:shorts|embed|live)/([\w-]+)}, 1]
    id ||= uri.host.to_s.include?("youtu.be") ? uri.path.delete_prefix("/") : Rack::Utils.parse_query(uri.query)["v"]
    return if id.blank?

    "https://www.youtube.com/embed/#{id}"
  rescue URI::InvalidURIError
    nil
  end

  def spotify_embed_url
    uri = URI.parse(source_url)
    parts = uri.path.split("/").reject(&:blank?)
    return unless parts.length >= 2

    "https://open.spotify.com/embed/#{parts[-2]}/#{parts[-1]}"
  rescue URI::InvalidURIError
    nil
  end

  def persisted_whyp_embed_url
    self[:embed_url] if has_attribute?(:embed_url) && self[:embed_url].present?
  end

  def whyp_embed_url
    # https://whyp.it/tracks/123 or www., with the share token a private track
    # needs carried over. The embed is whyp.it's canonical /embeds/track/ path;
    # /tracks/123/embed answered 200 only because the site serves its app shell
    # for any path.
    uri = URI.parse(source_url)
    id = uri.path[%r{/tracks/(\d+)}, 1]
    return unless id

    share = Rack::Utils.parse_query(uri.query).select do |key, value|
      %w[token in].include?(key) && value.present?
    end
    query = URI.encode_www_form(share)
    "https://whyp.it/embeds/track/#{id}#{"?#{query}" unless query.empty?}"
  rescue URI::InvalidURIError
    nil
  end
end
