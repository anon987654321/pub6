# frozen_string_literal: true

require "tempfile"

class Item < ApplicationRecord
  include MoneyInOre
  money_reader :price

  # Wears-well-with: explainable typed-attribute neighbours from this owner's
  # wardrobe (WearsWellWith). Brute-force cosine at wardrobe scale; no vector
  # index, and every match names the shared attributes that produced it.
  def wears_well_with(limit: 4, minimum: 0.2)
    WearsWellWith.new(self).neighbors(limit: limit, minimum: minimum)
  end

  include Shared::Reactable
  include Shared::Notifiable
  include Shared::PhotoSet
  belongs_to :user
  has_one :garment_embedding, dependent: :destroy
  has_one :sustainability_metric, dependent: :destroy
  has_one :declutter_review, dependent: :destroy
  has_one :declutter_outcome, dependent: :destroy
  has_many :outfit_items, dependent: :destroy
  has_many :outfits, through: :outfit_items
  has_many :wear_logs, dependent: :destroy
  has_many :affiliate_links, dependent: :destroy
  has_many :declutter_challenges, dependent: :destroy
  has_many :wardrobe_items, dependent: :destroy
  has_many :creator_wardrobe_items, dependent: :destroy
  has_many :recommendations, dependent: :destroy
  # What somebody wrote about a garment outlives it.
  has_many :posts, dependent: :nullify
  # packing_list_items carries a foreign key to items and nothing here declared
  # it, so deleting a garment that was on any packing list raised
  # ActiveRecord::InvalidForeignKey. destroy rather than nullify: a packing entry
  # naming a garment that no longer exists is a row that renders as a blank line.
  has_many :packing_list_items, dependent: :destroy, strict_loading: false

  # Named variants match WardrobeMediaJob — keep dimensions in lockstep so
  # list/show helpers hit preprocessed digests instead of inventing new sizes.
  # libvips ForeignKeep::ICC is bit 8: preserve the colour profile while
  # excluding EXIF (including GPS), XMP, IPTC and incidental metadata from
  # public display derivatives. Active Storage keeps the uploaded original
  # blob unchanged; Item and Outfit share these exact transformations.
  PHOTO_VARIANTS = {
    thumb: { resize_to_limit: [ 240, 240 ], saver: { keep: 8 } },
    card: { resize_to_limit: [ 720, 960 ], saver: { keep: 8 } },
  }.freeze

  has_many_attached :photos do |attachable|
    PHOTO_VARIANTS.each do |name, transformations|
      attachable.variant(name, **transformations)
    end
  end

  # photos_attachments + blob + variant_records so responsive_image_tag does not
  # N+1 variant lookups on grid/carousel pages (see wardrobe_showcase).
  scope :with_photos_for_display, -> {
    includes(photos_attachments: { blob: :variant_records })
  }

  validates :title, :category, presence: true
  validates :times_worn, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true
  validates :price_cents, numericality: { greater_than_or_equal_to: 0, only_integer: true }, allow_nil: true

  # broadcasts_refreshes omitted on 1-CPU VPS: each save enqueues Turbo::Streams::BroadcastStreamJob
  # and media/AI pipelines touch items many times per upload (queue depth >> 1000).

  scope :joy, -> { where(spark_joy: true) }
  scope :by_category, ->(c) { where(category: c) }
  scope :by_mood, ->(m) { where(mood_effect: m) }
  # Tags are free text, so an owner's "jobb" is the rules' "work".
  scope :by_occasion, lambda { |wanted|
    known = GarmentWords.occasion(wanted) || wanted.to_s.strip.downcase
    tagged = where.not(occasion_tags: [ nil, "" ]).pluck(:id, :occasion_tags)
    where(id: tagged.filter_map { |id, tags| id if GarmentWords.english(tags).include?(known) })
  }
  scope :current_self, -> { where(life_phase: "current") }
  scope :recent, -> { order(created_at: :desc) }
  scope :worn_most, -> { order(times_worn: :desc) }
  scope :never_worn, -> { where("times_worn = 0 OR times_worn IS NULL") }
  # The SQL twin of #underused? — kept adjacent so the threshold cannot drift
  # between the two. WardrobeAnalytics used to answer this by loading every
  # row and calling the Ruby predicate.
  scope :underused, -> { where("COALESCE(times_worn, 0) < 3") }
  scope :aging_unworn, -> { never_worn.where("purchase_date < ?", 6.months.ago) }
  scope :embeddable, -> { where.not(title: [ nil, "" ]).where.not(category: [ nil, "" ]) }
  scope :active_wardrobe, -> { where.not(lifecycle_state: %w[released donated sold recycled]) }
  # What is still in rotation: active_wardrobe minus the declutter box.
  #
  # The distinction matters for anything that *recommends* a garment. A boxed
  # item is one you have already decided about, and active_wardrobe keeps it —
  # so the dressing room offered it, the Style Assistant put it on you, and the
  # idle figure nagged you to wear it. Inventory figures still count it, because
  # you do still own it.
  scope :in_rotation, -> { active_wardrobe.where.not(lifecycle_state: "declutter_box") }
  scope :declutter_box, -> { where(lifecycle_state: "declutter_box") }
  scope :sentimental, -> { where(lifecycle_state: "sentimental_archive") }
  scope :seasonal_archived, -> { where(lifecycle_state: "seasonal_archive") }

  def self.for_lifecycle(key)
    case key.to_s
    when "all" then all
    when "box", "declutter_box" then declutter_box
    when "memory", "sentimental" then sentimental
    when "seasonal" then seasonal_archived
    when "repair" then where(lifecycle_state: "repair")
    else active_wardrobe
    end
  end

  USAGE_FILTERS = { "never_worn" => :never_worn, "underused" => :underused }.freeze

  # The wardrobe list as the index and its appended pages both filter it:
  # lifecycle chip, usage (the analytics chips) and category. The category
  # select only hid loaded cards, so every page infinite scroll added came
  # in unfiltered.
  def self.listed(lifecycle: nil, usage: nil, category: nil)
    scope = for_lifecycle(lifecycle)
    scope = scope.public_send(USAGE_FILTERS[usage]) if USAGE_FILTERS.key?(usage)
    category.present? ? scope.where(category:) : scope
  end

  CATEGORIES = %w[Tops Bottoms Dresses Shoes Accessories Outerwear].freeze
  SEASONS = %w[Spring Summer Autumn Winter All-Season].freeze
  MOOD_EFFECTS = %w[energising calming confident playful neutral].freeze
  LIFE_PHASES = %w[current past-self aspirational].freeze
  OCCASIONS = %w[work casual formal gym date travel].freeze
  LIFECYCLE_STATES = %w[active repair clean_needed tailor declutter_box sentimental_archive seasonal_archive resale donate sold donated recycled released].freeze

  def cost_per_wear
    return nil unless price_cents.present? && times_worn.to_i.positive?

    (price_cents / 100.0 / times_worn).round(2)
  end

  def underused?
    times_worn.to_i < 3
  end

  def capsule_candidate?
    spark_joy? && !released? && !in_declutter_box?
  end

  def occasions
    occasion_tags.to_s.split(",").map(&:strip).reject(&:blank?)
  end

  def wear!(worn_on: Date.current, outfit: nil, context: nil)
    with_lock do
      log = wear_logs.create!(user_id:, outfit:, worn_on:, context:)
      increment!(:times_worn)
      # Entering a historical wear must not move the most recent wear backward.
      if has_attribute?(:last_worn_on)
        update!(last_worn_on: [ last_worn_on, log.worn_on ].compact.max, lifecycle_state: "active")
      end
      touch
    end
  end

  def embedding_text
    [ title, category, color, brand, material, season, mood_effect, life_phase, occasion_tags ].compact.join(" ")
  end

  # +alike+ is how many garments share this one's duplicate_key, itself
  # included, for a caller that scores a whole wardrobe and has counted them.
  def declutter_score(alike: nil)
    DeclutterScore.new(self, alike:).score
  end

  def declutter_recommendation
    DeclutterScore.new(self).recommendation
  end

  # The category as the reader's sentences carry it: "topper", "outerwear".
  def self.category_name(category)
    I18n.t("items.item_categories.#{category.to_s.downcase}", default: category.to_s).downcase
  end

  def category_name = self.class.category_name(category)

  # A garment nobody has described is like no other: without this, every
  # untagged top was a duplicate of every other untagged top.
  def duplicate_key
    return "item:#{id}" if [ color, material, brand ].all?(&:blank?)

    [ category, color, material, brand ].map { |value| value.to_s.strip.downcase.presence || "unknown" }.join(":")
  end

  def in_declutter_box? = lifecycle_state == "declutter_box"
  def released? = %w[released donated sold recycled].include?(lifecycle_state)
  def sentimental? = lifecycle_state == "sentimental_archive"

  # One owner: the controller that suggests a season and the model that compares
  # against it must agree.
  def self.current_season
    case Time.current.month
    when 3..5 then "Spring"
    when 6..8 then "Summer"
    when 9..11 then "Autumn"
    else "Winter"
    end
  end

  def current_season = self.class.current_season

  # Each answers whether it moved the garment, so the flash can count them.
  def archive_out_of_season!
    return false unless season.present? && season != "All-Season" && season != current_season

    update!(lifecycle_state: "seasonal_archive")
  end

  def resurface_seasonal!
    return false unless lifecycle_state == "seasonal_archive" && (season == current_season || season == "All-Season")

    update!(lifecycle_state: "active")
  end

  # The owner's word for the colour stands; a hex value is one this wrote.
  def extract_dominant_color!
    return unless photos.attached?
    return if color.present? && !color.start_with?("#")

    photo = photos.first
    tempfile = nil
    begin
      require "vips"
      tempfile = Tempfile.new([ "item", File.extname(photo.filename.to_s.presence || ".jpg") ])
      tempfile.binmode
      tempfile.write(photo.download)
      tempfile.rewind
      image = Vips::Image.new_from_file(tempfile.path)
      image = image.flatten(background: 255) if image.has_alpha?
      # A grey photo has one band, and its missing green and blue read as red.
      image = image.colourspace(:srgb)
      # resize to 1px for approx dominant/average color
      thumb = image.resize(1.0 / [ image.width, image.height ].max.to_f)
      px = thumb.getpoint(0, 0)
      r = px[0].to_i.clamp(0, 255)
      g = px[1].to_i.clamp(0, 255)
      b = px[2].to_i.clamp(0, 255)
      hex = "#%02x%02x%02x" % [ r, g, b ]
      update!(color: hex)
    rescue StandardError => e
      Rails.logger.warn("vips dominant color extract failed for item #{id}: #{e.message}")
    ensure
      tempfile&.close!
    end
  end
end
