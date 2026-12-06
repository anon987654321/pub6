# frozen_string_literal: true

class Dating::Profile < ApplicationRecord
  include CityTenantable
  include Shared::GeoLocatable
  include Shared::MediaProcessable
  include Shared::Reactable
  include Shared::RichTextLength

  GENDERS = %w[man woman nonbinary other].freeze
  LOOKING_FOR = (GENDERS + [ "everyone" ]).freeze
  RELATIONSHIP_GOALS = %w[long_term short_term friendship exploring].freeze

  # A prime modulus with a per-viewer multiplier, not a per-viewer offset:
  # adding a constant to every id shifts all of them equally and leaves the
  # order unchanged, which is exactly what the first version of this did.
  SHUFFLE_MODULUS = 997

  # The deck touches last_active_at on every render, which made the hottest page
  # in the vertical write twice per open; the recency bucket it feeds moves on
  # two-hour boundaries, so a five-minute throttle is invisible to the reader.
  ACTIVE_TOUCH_WINDOW = 5.minutes

  tracks_activity created: "DatingProfileCreated", updated: "DatingProfileUpdated", source_vertical: "dating", visibility: "private", actor: :user

  belongs_to :user
  belongs_to :neighborhood, optional: true
  has_many :verifications, class_name: "Dating::Verification", dependent: :destroy
  has_many :prompts, class_name: "Dating::Prompt", dependent: :destroy, counter_cache: true
  has_many_attached :photos
  process_media_variants :photos, variants: {
    thumb: { resize_to_limit: [ 400, 600 ], format: :webp },
    card: { resize_to_limit: [ 800, 1_200 ], format: :webp },
  }

  validates :age, numericality: { only_integer: true, greater_than_or_equal_to: 18, less_than: 100 }
  validates :gender,      inclusion: { in: GENDERS },     allow_nil: true
  validates :looking_for, inclusion: { in: LOOKING_FOR }, allow_nil: true
  validates :minimum_partner_age, :maximum_partner_age, numericality: { only_integer: true, greater_than_or_equal_to: 18, less_than: 100 }
  validates :relationship_goal, inclusion: { in: RELATIONSHIP_GOALS }, allow_blank: true
  # bio holds Tiptap's HTML; the maximum measures the text inside it.
  validates_rich_text_length :bio, maximum: 500
  validate :partner_age_range_ordered
  validate :photos_present_when_visible

  # Denormalised from the accepted verification: every deck card reads it.
  scope :verified, -> { where.not(verified_at: nil) }
  scope :visible, -> { joins(:user).where(visible: true).where("age >= 18").where(users: { deleted_at: nil, deletion_scheduled_at: nil }) }
  # `visible` is the flag+age filter; deck surfaces add `with_photos`, because a
  # profile with no photos renders as a blank card.
  scope :with_photos, -> { joins(:photos_attachments).distinct }
  # nearby (bbox) and haversine come from Shared::GeoLocatable.
  scope :in_neighborhood, ->(neigh) { neigh ? where(neighborhood_id: neigh.id) : all }

  # Mutual orientation for discovery: show the viewer only the gender they're
  # looking for (unless "everyone"/blank), and only profiles who'd want the
  # viewer back. nil/"everyone" stay open on both sides, so nobody is filtered to
  # an empty deck by leaving a preference unset.
  scope :oriented_for, lambda { |viewer|
    relation = all
    relation = relation.where(gender: viewer.looking_for) if GENDERS.include?(viewer&.looking_for)
    relation = relation.where(looking_for: [ viewer.gender, "everyone", nil ]) if viewer&.gender.present?
    relation
  }

  # Both people must fit each other's adult age range; a preference is not
  # a score. Existing profiles default to the full adult range.
  scope :compatible_ages_for, ->(viewer) {
    if viewer&.age.present?
      where(age: viewer.minimum_partner_age..viewer.maximum_partner_age)
        .where("dating_profiles.minimum_partner_age <= :age AND dating_profiles.maximum_partner_age >= :age", age: viewer.age)
    else
      all
    end
  }

  # The deck was ORDER BY RANDOM(). Orientation, neighbourhood and a 20 km
  # radius filtered the pool and nothing ranked it, so someone who last opened
  # this in March sat beside someone who is online now.
  #
  # Three ingredients, in this order: recency, because a deck full of dormant
  # accounts is a deck nobody matches on; effort, because a profile with prompts
  # answered gives the viewer something to reply to; and a per-viewer, per-day
  # shuffle, without which the same profile is top of everyone's deck forever.
  # Deliberately not "attractiveness", engagement or any like-count feedback
  # loop: ranking people by the attention they already get concentrates the
  # deck on a handful of accounts.
  RECENCY_SQL = <<~SQL.squish
    CASE
      WHEN dating_profiles.last_active_at IS NULL THEN 3
      WHEN dating_profiles.last_active_at > datetime('now', '-2 days')  THEN 0
      WHEN dating_profiles.last_active_at > datetime('now', '-14 days') THEN 1
      ELSE 2
    END
  SQL

  # The deck order. Its two placeholders are the per-viewer multiplier and the modulus.
  RANKED_ORDER_SQL = <<~SQL.squish
    #{RECENCY_SQL} ASC,
    dating_profiles.prompts_count DESC,
    ((dating_profiles.id * ?) % ?) ASC,
    dating_profiles.id ASC
  SQL

  def self.ranked_for(viewer, seed: Date.current.to_s)
    multiplier = (Digest::MD5.hexdigest("#{seed}:#{viewer&.id}")[0, 6].to_i(16) % (SHUFFLE_MODULUS - 1)) + 1
    # ORDER BY takes no bind parameter, so the two integers are quoted by
    # sanitize_sql_array instead. Interpolating them, even through Integer(),
    # still read to Brakeman as possible SQL injection and failed brgen CI.
    order(Arel.sql(sanitize_sql_array([RANKED_ORDER_SQL, multiplier, SHUFFLE_MODULUS])))
  end

  # The stored values are English identifiers; every surface shows the label.
  def self.gender_options = options_for(GENDERS, "dating.genders")
  def self.looking_for_options = options_for(LOOKING_FOR, "dating.looking_for_options")
  def self.relationship_goal_options = options_for(RELATIONSHIP_GOALS, "dating.relationship_goals")

  def self.options_for(values, scope) = values.map { |value| [ I18n.t("#{scope}.#{value}"), value ] }
  private_class_method :options_for

  def relationship_goal_label = label_for(relationship_goal, "dating.relationship_goals")
  def gender_label = label_for(gender, "dating.genders")
  def looking_for_label = label_for(looking_for, "dating.looking_for_options")

  def name = user.display_name

  # Distinct from updated_at, which changes when a photo variant is processed in
  # the background and would otherwise read as someone being around.
  def touch_activity!
    return if last_active_at.present? && last_active_at > ACTIVE_TOUCH_WINDOW.ago

    update_columns(last_active_at: Time.current, updated_at: Time.current)
  end

  def clear_location_ping_when_not_discoverable
    return if visible? && location_discovery_enabled? && verified_at.present?

    Dating::LocationPing.where(user_id: user_id).delete_all
  end

  def recency_key
    return "dating.recency.unknown" if last_active_at.blank?

    age = Time.current - last_active_at
    if age < 2.hours then "dating.recency.now"
    elsif age < 2.days then "dating.recency.recent"
    elsif age < 14.days then "dating.recency.week"
    else "dating.recency.older"
    end
  end

  def liked_by?(user) = Dating::Like.exists?(liker: user, likee: self.user)
  def disliked_by?(user) = Dating::Dislike.exists?(disliker: user, dislikee: self.user)
  def matched_with?(user)
    Dating::Match.where(status: "matched")
      .where("(initiator_id = ? AND receiver_id = ?) OR (initiator_id = ? AND receiver_id = ?)",
             self.user_id, user.id, user.id, self.user_id).exists?
  end

  private

  def label_for(value, scope) = I18n.t("#{scope}.#{value}") if value.present?

  def partner_age_range_ordered
    return if minimum_partner_age.nil? || maximum_partner_age.nil? || minimum_partner_age <= maximum_partner_age

    errors.add(:maximum_partner_age, :greater_than_or_equal_to, count: minimum_partner_age)
  end

  def photos_present_when_visible
    return unless visible?
    return if photos.attached?

    errors.add(:photos, :required_when_visible)
  end
end
