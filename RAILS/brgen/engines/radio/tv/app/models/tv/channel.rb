# frozen_string_literal: true

class Tv::Channel < ApplicationRecord
  include CityTenantable

  # Engine-ized Shared via rails-shared
  include Shared::Notifiable
  tracks_activity created: "TvChannelCreated", updated: "TvChannelUpdated", source_vertical: "tv", actor: :user
  include Shared::MediaProcessable
  include Shared::Reactable

  belongs_to :user
  has_many :videos, class_name: "Tv::Video", foreign_key: :tv_channel_id, dependent: :destroy,
                           inverse_of: :channel
  has_many :shows, class_name: "Tv::Show", foreign_key: :channel_id, dependent: :destroy,
                           inverse_of: :channel
  # A stream belongs to whoever went live; the channel is only where it showed.
  has_many :live_streams, class_name: "Tv::LiveStream", foreign_key: :channel_id, dependent: :nullify,
           inverse_of: :channel
  has_many :broadcasts, class_name: "Tv::Broadcast", foreign_key: :tv_channel_id, dependent: :destroy,
                           inverse_of: :channel
  has_many :subscriptions, class_name: "Tv::Subscription", foreign_key: :tv_channel_id, dependent: :destroy,
                           inverse_of: :channel
  has_many :subscribers, through: :subscriptions, source: :user
  has_one_attached :banner
  has_one_attached :avatar
  process_media_variants :avatar, variants: {
    thumb: { resize_to_limit: [ 240, 240 ], format: :webp },
  }
  process_media_variants :banner, variants: {
    hero: { resize_to_limit: [ 1_600, 600 ], format: :webp },
    card: { resize_to_limit: [ 800, 300 ], format: :webp },
  }

  validates :name, :slug, presence: true
  validates :slug, uniqueness: true, format: { with: /\A[a-z0-9_-]+\z/ }
  before_validation :name_the_address, on: :create

  scope :publicly_visible, -> { joins(:user).where(users: { deleted_at: nil, deletion_scheduled_at: nil }) }
  scope :popular, -> { order(subscribers_count: :desc) }
  # Whether each channel is live, read in the list query itself rather than one
  # EXISTS per row.
  LIVE_NOW_SQL = <<~SQL.squish
    EXISTS (SELECT 1 FROM tv_broadcasts WHERE tv_broadcasts.tv_channel_id = tv_channels.id
            AND tv_broadcasts.status = 'live') AS live_now
  SQL
  scope :with_live_flag, -> { select(arel_table[Arel.star]).select(Arel.sql(LIVE_NOW_SQL)) }

  def to_param = slug
  def live?
    return ActiveModel::Type::Boolean.new.cast(self[:live_now]) if has_attribute?(:live_now)

    broadcasts.where(status: "live").exists?
  end

  private

  # The address is drawn from the name and unique across every city. A taken one
  # gets a number, and a name with no Latin letters gets a plain one; the form
  # has no address field, so either used to be a refusal nobody could act on.
  def name_the_address
    return if slug.present?

    base = name.to_s.parameterize.presence
    return if base.nil? && name.blank?

    base ||= "kanal"
    taken = ActsAsTenant.without_tenant { self.class.where("slug = :s OR slug LIKE :like", s: base, like: "#{base}-%").pluck(:slug) }
    self.slug = ([ base ] + (2..taken.size + 2).map { |n| "#{base}-#{n}" }).find { |candidate| taken.exclude?(candidate) }
  end
end
