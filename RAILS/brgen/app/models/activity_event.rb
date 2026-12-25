# frozen_string_literal: true

class ActivityEvent < ApplicationRecord
  belongs_to :actor, class_name: "User", optional: true

  # The polymorphic subject, when a batch loader has already fetched it.
  # subject_type/subject_id are not a Rails polymorphic association, so nothing
  # memoises the lookup: for_city_home resolved each subject to decide the city
  # and activity_event_href then resolved the same row again to build the link.
  # Carrying it on the instance makes the strip cost one query per type total.
  attr_accessor :activity_subject

  validates :source_vertical, :event_name, :subject_type, :subject_id, presence: true

  scope :visible, -> { where(moderation_state: "clean") }
  scope :recent, -> { order(created_at: :desc) }
  # What the city and a profile's visitors may be told a person did. Named here
  # because visibility defaults to public when an event is recorded, and the
  # table also holds messages sent, orders placed, searches saved and places and
  # shows looked at: all of them stood on the sender's public profile.
  PUBLIC_EVENTS = %w[
    PostCreated CommentCreated EventCreated
    ListingCreated MarketplaceStoreCreated MarketplaceDealCreated MarketplaceReviewCreated
    TakeawayRestaurantCreated TakeawayMenuItemCreated TakeawayReviewCreated
    VideoPublished TvChannelCreated TvShowCreated TvEpisodeCreated TvCommentCreated
    BroadcastScheduled BroadcastStarted LiveStreamScheduled LiveStreamStarted
    PlaylistCreated PlaylistSetCreated PlaylistTrackCreated PlaylistListeningPartyStarted
  ].freeze

  scope :public_only, -> { where(visibility: "public", event_name: PUBLIC_EVENTS) }
  # An event follows its subject as it is now: a removed post, a private
  # playlist or an unpublished show must not surface its title here. Checked at
  # read time because the event row is written once, at creation, and never
  # learns of the change.
  scope :readable_by, lambda { |viewer|
    gates = readable_subjects(viewer)
    gates.reduce(where.not(subject_type: gates.keys)) do |events, (type, subjects)|
      events.or(where(subject_type: type, subject_id: subjects.reorder(nil).select(:id)))
    end
  }

  # What `viewer` may open, per subject type that can be hidden.
  def self.readable_subjects(viewer)
    posts = Post.kept.visible_to(viewer)
    sets = Playlist::Set.publicly_listed
    shows = Tv::Show.published
    {
      "Post" => posts,
      "Comment" => Comment.kept.where.not(commentable_type: "Post")
                          .or(Comment.kept.where(commentable_type: "Post", commentable_id: posts.select(:id))),
      "Event" => Event.published,
      "Marketplace::Listing" => Marketplace::Listing.publicly_visible,
      "Marketplace::Store" => Marketplace::Store.publicly_visible,
      "Takeaway::Restaurant" => Takeaway::Restaurant.publicly_visible,
      "Tv::Video" => Tv::Video.publicly_visible,
      "Tv::Show" => shows,
      "Tv::Episode" => Tv::Episode.where(show_id: shows.select(:id)),
      "Playlist::Playlist" => Playlist::Playlist.public_playlists,
      "Playlist::Set" => sets,
      "Playlist::Track" => Playlist::Track.publicly_visible,
      "Playlist::ListeningParty" => Playlist::ListeningParty.where(playlist_set_id: sets.select(:id)),
    }
  end

  # On a profile the event also says who wrote the post, so an anonymous or
  # Live post's event would unmask its author.
  scope :attributable, lambda {
    where.not(subject_type: "Post").or(where(subject_type: "Post", subject_id: Post.attributed.select(:id)))
  }

  # The verticals the activity page offers as filters, in the order shown.
  # "general" stands where "core" stood: no event was ever filed under core.
  FILTER_VERTICALS = %w[marketplace takeaway dating tv playlist general].freeze

  # Public vertical births for the city-home strip. Posts stay on the feed;
  # this is interconnection, not a second timeline.
  HOME_STRIP_EVENTS = %w[
    ListingCreated
    TakeawayRestaurantCreated
    MarketplaceStoreCreated
    MarketplaceDealCreated
    VideoPublished
    EventCreated
  ].freeze

  def self.for_city_home(city, limit: 8)
    return none unless city

    candidates = visible.public_only.readable_by(nil).where(event_name: HOME_STRIP_EVENTS)
                                .joins(:actor)
                                .where(users: { guest: false, deleted_at: nil, deletion_scheduled_at: nil })
                                .recent.limit(limit * 4).to_a
    subjects = subjects_for(candidates)
    candidates.each { |event| event.activity_subject = subjects[[ event.subject_type.to_s, event.subject_id ]] }
    candidates.select { |event| in_city?(event, city, subjects) }.first(limit)
  end

  # One query per subject_type instead of one per event. in_city? loads the
  # subject whenever an event carries no matching locality, and this strip reads
  # limit * 4 events, so the city home page paid up to that many single-row
  # lookups — 12 against takeaway_restaurants alone, which is what
  # query_budget_test measured. :channel and :listing are preloaded because
  # in_city? walks them for the two models with no city_id of their own.
  def self.subjects_for(events)
    events.group_by(&:subject_type).each_with_object({}) do |(type, group), out|
      klass = type.to_s.safe_constantize
      next unless klass.respond_to?(:where)

      preload = %i[channel listing].select { |name| klass.reflect_on_association(name) }
      scope = preload.any? ? klass.includes(*preload) : klass
      scope.where(id: group.map(&:subject_id)).each { |record| out[[ type.to_s, record.id ]] = record }
    rescue StandardError => e
      # One unreadable subject type must not hide the feed, but it must leave a trace.
      Rails.logger.warn("activity feed: #{type} subjects skipped: #{e.class}")
      next
    end
  end

  def self.in_city?(event, city, subjects = nil)
    labels = [ city.try(:name), city.try(:domain) ].compact
    if event.locality.present? && labels.any? { |label| event.locality.to_s.casecmp?(label.to_s) }
      return true
    end

    record = if subjects
               subjects[[ event.subject_type.to_s, event.subject_id ]]
    else
               event.subject_type.to_s.safe_constantize&.find_by(id: event.subject_id)
    end
    return false unless record

    city_id = record.try(:city_id)
    city_id = record.try(:channel).try(:city_id) if city_id.blank?
    city_id = record.try(:listing).try(:city_id) if city_id.blank?
    return city_id == city.id if city_id.present?

    event.locality.blank?
  end
end
