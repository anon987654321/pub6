# frozen_string_literal: true

# Incoming PWA shares are private staging records, not public posts. A share only
# becomes a Post after its owner reviews it and explicitly publishes it.
class ShareDraft < ApplicationRecord
  MAX_IMAGES = 5
  MAX_MEDIA = MAX_IMAGES + 1
  LIFETIME = 24.hours

  belongs_to :user
  belongs_to :city

  has_many_attached :images
  has_one_attached :video

  validates :title, presence: true, length: { maximum: 300 }
  validates :content, length: { maximum: 40_000 }
  validate :within_media_count
  before_validation :set_expiry, on: :create

  scope :expired, -> { where(expires_at: ..Time.current) }

  # Images, and at most one video, within the draft's limits; nil otherwise.
  def self.partition_uploads(uploads)
    kinds = uploads.group_by { |file| file.content_type.to_s.downcase[%r{\A(image|video)/}, 1] }
    images = kinds.fetch("image", [])
    videos = kinds.fetch("video", [])
    return if kinds.key?(nil) || images.size > MAX_IMAGES || videos.size > 1 ||
              uploads.size > MAX_MEDIA

    [ images, videos ]
  end

  def stage_media(images:, videos:)
    self.images.attach(images) if images.any?
    video.attach(videos.first) if videos.any?
    self
  end

  # The first image is the cover; subsequent images retain gallery order.
  # Attach existing blobs instead of copying the staged files.
  def attach_media_to(post)
    blobs = images.blobs
    post.image.attach(blobs.first) if blobs.any?
    post.images.attach(blobs.drop(1)) if blobs.size > 1
    post.video.attach(video.blob) if video.attached?
    post
  end

  private

  def set_expiry
    self.expires_at ||= LIFETIME.from_now
  end

  def within_media_count
    image_count = images.blobs.size
    errors.add(:images, "cannot contain more than #{MAX_IMAGES} files") if image_count > MAX_IMAGES
    errors.add(:base, "cannot contain more than #{MAX_MEDIA} media files") if image_count + (video.attached? ? 1 : 0) > MAX_MEDIA
  end
end
