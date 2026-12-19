# frozen_string_literal: true

module Brgen
  module HomeFeed
    # One cadence for Brgen and amber, owned by Shared::FeedSlots. The first
    # unit follows the third post; every third post after that may carry one.
    AFFILIATE_EVERY = Shared::FeedSlots::CADENCE
    PROMOTION_EVERY = AFFILIATE_EVERY * 3
    VERTICAL_PROMOTIONS = %i[
      playlist
      marketplace
      takeaway
      messenger
      maps
      tv
      dating
      ai
    ].freeze

    # A track from Playlist Brgen sits at 5, 20, 35…, where neither the affiliate
    # cadence (3, 6, 9…) nor the promotion (9, 18, 27…) lands, and the choice
    # turns with the day so the front page plays something new.
    PLAYLIST_EVERY = 15
    PLAYLIST_AT = 5

    module_function

    def following?(feed:)
      feed.to_s == "following"
    end

    def communities?(feed:)
      feed.to_s == "communities"
    end

    # A signed-in reader with no followed accounts would otherwise see only
    # their own posts in the Following lane. Keep that lane useful without
    # turning signup or a follow graph into a wall: union the existing timeline
    # with this city's existing hot posts, and label the fallback in the view.
    def following_cold_start?(feed:, authenticated:, user:)
      following?(feed:) && authenticated && user.respond_to?(:follows_as_follower) &&
        !user.follows_as_follower.exists?
    end

    def following_with_city_popular(user)
      visible = Post.kept.visible_to(user)
      followed_ids = user.timeline_posts.reorder(nil).select(:id)
      popular_ids = Post.hot.visible_to(user).reorder(nil).select(:id)

      visible.where(id: followed_ids)
              .or(visible.where(id: popular_ids))
              .distinct
              .order(Post::HOT_SQL)
    end

    # BRGEN-104. The front page is newest-first, and hot is the named
    # alternative.
    #
    # It was the other way round: every branch here ordered by HOT_SQL and
    # newest-first existed only as ?sort=latest reordering the result, so a
    # city feed that calls itself the city's now ranked by score and a post
    # could be hours old before it surfaced. Ranking is a thing a reader asks
    # for; freshness is what a feed is.
    #
    # latest is still accepted and still means fresh — it is what every
    # existing link says — so no URL anyone has bookmarked changes meaning.
    def scope(feed: nil, authenticated: false, user: Current.user, sort: nil)
      ranked = ranked?(sort:)
      base =
        if communities?(feed:) && authenticated
          user.community_feed
        elsif following_cold_start?(feed:, authenticated:, user:)
          following_with_city_popular(user)
        elsif following?(feed:) && authenticated
          ranked ? user.timeline_posts.hot : user.timeline_posts.fresh
        else
          ranked ? Post.hot : Post.fresh
        end
      exclude_blocked(Post.visible_to(user).merge(base), user)
    end

    def media_only(relation)
      image = Post.where(id: relation.joins(:image_attachment).select(:id))
      images = Post.where(id: relation.joins(:images_attachments).select(:id))
      videos = Post.where(id: relation.joins(:video_attachment).select(:id))
      relation.merge(image.or(images).or(videos)).distinct
    end

    def ranked?(sort:)
      sort.to_s == "hot"
    end

    def affiliate_position?(position:, last_position:, has_next_page: false)
      Shared::FeedSlots.affiliate_position?(position:, last_position:, has_next_page:)
    end

    def promotion_slot?(position)
      position.to_i.positive? && (position.to_i % PROMOTION_EVERY).zero?
    end

    def promotion_for(position)
      return unless promotion_slot?(position)

      index = (position.to_i / PROMOTION_EVERY) - 1
      VERTICAL_PROMOTIONS.fetch(index % VERTICAL_PROMOTIONS.length)
    end

    def playlist_slot?(position) = position.to_i % PLAYLIST_EVERY == PLAYLIST_AT

    def playlist_track_for(position, day: Date.current)
      return unless playlist_slot?(position)

      tracks = Brgen::PlaylistBergenManifest.embed_records
      tracks[((position.to_i / PLAYLIST_EVERY) + day.yday) % tracks.size] unless tracks.empty?
    end

    # A blocker never sees blocked users' posts in any feed.
    def exclude_blocked(relation, user)
      return relation unless user.respond_to?(:blocked_user_ids)

      ids = user.blocked_user_ids
      ids.any? ? relation.where.not(user_id: ids) : relation
    end
  end
end
