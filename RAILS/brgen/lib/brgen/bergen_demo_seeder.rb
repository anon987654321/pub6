# frozen_string_literal: true

require "yaml"
require "brgen/demo_mode"

module Brgen
  # Realistic Bergen / r/bergen-inspired demo content for brgen.no (TradeDoubler, demos).
  # Norwegian copy, local handles, staggered timestamps, optional picsum + postpro attachments.
  class BergenDemoSeeder
    include BergenDemoData
    include BergenDemoPlaylist

    def initialize(city, attach_media: !DemoMedia.skip_attach?)
      @city = city
      @attach_media = attach_media
      @users_by_username = {}
    end

    def seed!
      unless @city&.domain.to_s == "brgen.no"
        raise ArgumentError, "BergenDemoSeeder only seeds brgen.no; use PerCitySeeder for other city tenants"
      end

      unless Brgen::DemoMode.seed_allowed?
        raise "Refusing synthetic Brgen seed in this environment. " \
              "Use development/test or a disclosed demo deployment."
      end

      ActsAsTenant.with_tenant(@city) do
        neighborhoods = ensure_neighborhoods
        communities = ensure_communities
        seed_users
        seed_posts(communities)
        seed_listings
        seed_live_posts
        seed_playlists
        seed_dating
        seed_dating_likes
        seed_places(neighborhoods)
        seed_takeaway
        seed_tv
      end
    end

    private

    # Long-form posts stay out of the test database unless asked for: bin/ci
    # seeds it, and every counting test would then carry them.
    def editorial?
      !Rails.env.test? || ENV["SEED_EDITORIAL"] == "1"
    end

    def ensure_neighborhoods
      # Keyed by slug, which is how PLACES names one.
      NEIGHBORHOODS.to_h do |name, slug|
        [ slug, Neighborhood.find_or_create_by!(city: @city, slug: slug) { |row| row.name = name } ]
      end
    end

    def ensure_communities
      # Admin may pre-exist outside this tenant scope (username "admin" vs "admin_<slug>").
      admin = ActsAsTenant.without_tenant do
        User.strict_loading(false).find_by(email_address: "admin@#{@city.domain}") ||
          User.strict_loading(false).find_by(username: "admin_#{@city.slug}") ||
          User.strict_loading(false).find_by(username: "admin", city_id: @city.id) ||
          User.strict_loading(false).find_by(username: "admin") ||
          User.strict_loading(false).create!(
            email_address: "admin@#{@city.domain}",
            username: "admin_#{@city.slug}",
            password: (password = DemoMode.account_password),
            password_confirmation: password,
            seed_origin: "bergen_demo",
            city: @city
          )
      end

      Brgen::CityContent.community_slugs_for(@city.country_code).index_with do |slug|
        name, description = Brgen::PlausibleContent.community(slug, @city.name)
        Community.find_or_create_by!(slug: slug, city: @city) do |community|
          community.name = name || slug.capitalize
          community.description = description || "#{@city.name} – #{slug}"
          community.user = admin
        end
      end
    end

    def seed_users
      USERS.each do |_first_name, username|
        @users_by_username[username] = User.strict_loading(false).find_or_create_by!(
          email_address: "#{username}@#{@city.domain}"
        ) do |user|
          user.username = username
          user.seed_origin = "bergen_demo"
          user.password = user.password_confirmation = DemoMode.account_password
          user.city = @city
          user.latitude = @city.latitude.to_f + rand(-0.04..0.04)
          user.longitude = @city.longitude.to_f + rand(-0.04..0.04)
        end
      end
    end

    def seed_posts(communities)
      rows = FEATURED_POSTS + POSTS + (editorial? ? EDITORIAL_POSTS : []) + Shared::LinkEmbed.demo_posts(:brgen)
      rows.each do |row|
        next if Post.exists?(city: @city, title: row[:title])

        user = @users_by_username.fetch(row[:user])
        community = communities.fetch(row[:community])

        post = Post.create!(
          user: user,
          city: @city,
          community: community,
          title: row[:title],
          content: row[:content],
          anonymous: row[:anonymous] == true,
          link_embed: row[:link_embed],
          created_at: row[:hours_ago].hours.ago + rand(0..45).minutes
        )
        post.record_activity!("BergenDemoSeed") if post.respond_to?(:record_activity!)

        if @attach_media && row[:image]
          DemoMedia.attach_remote_postpro!(post, :image, seed: row[:image], preset: "random")
        end

        seed_comments!(post, row[:comments])
        seed_post_votes!(post, row)
      end
    end

    def seed_post_votes!(post, row)
      voters = @users_by_username.values.shuffle
      vote_target = row[:votes].to_i.positive? ? row[:votes].to_i : rand(2..5)
      vote_target.times do |index|
        voter = voters[index % voters.size]
        post.reactions.find_or_create_by!(user: voter, kind: %w[like love].sample)
        post.votes.find_or_create_by!(user: voter) { |vote| vote.value = 1 }
      end
    end

    def seed_listings
      base_lat, base_lng = base_coordinates

      LISTINGS.each do |row|
        next if Marketplace::Listing.exists?(title: row[:title])

        user = @users_by_username.fetch(row[:user])
        listing = Marketplace::Listing.create!(
          user: user,
          title: row[:title],
          description: row[:description],
          condition: row[:condition],
          price_cents: row[:price_cents],
          category: listing_category(row[:category]),
          location: @city.name,
          latitude: base_lat + rand(-0.03..0.03),
          longitude: base_lng + rand(-0.04..0.04),
          status: "active",
          created_at: rand(2..21).days.ago
        )
        if @attach_media
          DemoMedia.attach_remote_postpro!(listing, :photos, seed: row[:image], preset: "random")
        end
      end
    end

    # The city's own centre, or Bergen's when the row carries no coordinates.
    def base_coordinates
      lat, lng = @city.latitude.to_f, @city.longitude.to_f
      [ lat.zero? ? 60.3913 : lat, lng.zero? ? 5.3221 : lng ]
    end

    def seed_live_posts
      base_lat, base_lng = base_coordinates
      users = @users_by_username.values
      return if users.empty?

      LIVE_NOTES.each_with_index do |row, i|
        # Idempotent: one Live note per body prefix in city
        next if Post.live.where(city: @city).where("content LIKE ?", "#{row[:body][0, 40]}%").exists?

        post = create_live_post!(row, users[i % users.size], base_lat, base_lng)
        seed_live_votes!(post, users)
      end
    end

    def create_live_post!(row, user, base_lat, base_lng)
      body = row[:body]
      post = Post.new(
        user: user,
        city: @city,
        content: body,
        title: body.truncate(80),
        created_at: row[:hours_ago].hours.ago + rand(0..20).minutes
      )
      post.stamp_live_location!(
        lat: base_lat + rand(-0.02..0.02),
        lng: base_lng + rand(-0.03..0.03)
      )
      post.save!
      post.record_activity!("BergenLiveSeed") if post.respond_to?(:record_activity!)
      post
    end

    def seed_live_votes!(post, users)
      users.sample([ 2, users.size ].min).each do |voter|
        post.votes.find_or_create_by!(user: voter) { |vote| vote.value = 1 }
      end
    end

    def seed_dating
      DATING_BIOS.each do |row|
        user = @users_by_username.fetch(row[:user])
        profile = Dating::Profile.strict_loading(false).find_or_initialize_by(user: user)
        profile.assign_attributes(
          bio: row[:bio],
          age: row[:age],
          gender: row[:gender],
          looking_for: row[:looking_for],
          latitude: user.latitude,
          longitude: user.longitude,
          bydel: row[:bydel],
          visible: false
        )
        if @attach_media && !profile.photos.attached?
          DemoMedia.attach_remote_postpro!(profile, :photos, seed: row[:image], preset: "random", width: 600, height: 900)
        end
        profile.visible = profile.photos.attached?
        profile.save!
      end
    end

    # A row names a leaf slug; the reader-facing label comes from the locale,
    # so the stored name only has to be readable where it is shown raw.
    def listing_category(slug)
      return Marketplace::Category.first || Marketplace::Category.create!(name: "Diverse", slug: "diverse-bergen") if slug.blank?

      Marketplace::Category.find_or_create_by!(slug: slug) { |category| category.name = slug.split("-").last.capitalize }
    end

    # Rows are strings or { body:, reply_to: index } hashes. Replies insert in
    # list order so a reply to a reply still finds its parent's id.
    def seed_comments!(post, bodies)
      ids = {}
      Array(bodies).each_with_index do |row, index|
        body, reply_to = row.is_a?(Hash) ? [ row.fetch(:body), row[:reply_to] ] : [ row, nil ]
        parent_id = reply_to.nil? ? nil : ids.fetch(reply_to) { raise ArgumentError, "comment #{index} replies to unknown #{reply_to}" }
        created_at = post.created_at + (index + 1).minutes + rand(10..90).seconds
        Comment.insert_all([ {
          user_id: @users_by_username.values.sample.id,
          commentable_type: post.class.name,
          commentable_id: post.id,
          parent_id: parent_id,
          content: body,
          created_at: created_at,
          updated_at: created_at,
        } ])
        ids[index] = Comment.where(commentable_type: post.class.name, commentable_id: post.id,
                                   content: body, parent_id: parent_id).pick(:id)
      end
      post.touch
    end

    def seed_dating_likes
      DATING_MUTUAL_PAIRS.each do |a_name, b_name|
        a = @users_by_username.fetch(a_name)
        b = @users_by_username.fetch(b_name)
        Dating::Like.find_or_create_by!(liker: a, likee: b)
        Dating::Like.find_or_create_by!(liker: b, likee: a)
      end

      DATING_ONE_WAY_LIKES.each do |liker_name, likee_name|
        Dating::Like.find_or_create_by!(
          liker: @users_by_username.fetch(liker_name),
          likee: @users_by_username.fetch(likee_name)
        )
      end
    end

    def seed_places(neighborhoods)
      return unless defined?(Place) && Place.table_exists?

      PLACES.each do |row|
        existing = Place.find_by(city: @city, slug: row[:slug])
        if existing
          # Repair the one known placeholder typo from the old demo catalogue,
          # but leave any later operator correction untouched.
          if row[:slug] == "vilvite" && existing.address == "Thormøhlens check 51"
            existing.update!(address: row[:address])
          end
          next
        end

        place = Place.create!(
          city: @city,
          neighborhood: neighborhoods[row[:neighborhood]],
          name: row[:name],
          slug: row[:slug],
          kind: row[:kind],
          address: row[:address],
          latitude: row[:latitude],
          longitude: row[:longitude]
        )
        next unless @attach_media && row[:image]

        DemoMedia.attach_remote_postpro!(place, :photo, seed: row[:image], preset: "random")
      end
    end

    def seed_takeaway
      RESTAURANTS.each do |row|
        next if Takeaway::Restaurant.exists?(name: row[:name])

        restaurant = create_takeaway_restaurant!(row)
        seed_takeaway_menu!(restaurant, row[:menu])
      end
    end

    def create_takeaway_restaurant!(row)
      user = @users_by_username.fetch(row[:user])
      restaurant = Takeaway::Restaurant.create!(
        user: user,
        name: row[:name],
        cuisine_type: row[:cuisine_type],
        address: row[:address],
        active: true, demo: true,
        delivery_fee_cents: row[:delivery_fee_cents],
        min_order_cents: row[:min_order_cents],
        latitude: row[:latitude],
        longitude: row[:longitude],
        rating: row[:rating]
      )
      restaurant.update_column(:city, @city.name) if restaurant.has_attribute?(:city)
      restaurant
    end

    def seed_takeaway_menu!(restaurant, menu)
      Array(menu).each do |item_row|
        menu_item = Takeaway::MenuItem.create!(
          restaurant: restaurant,
          name: item_row[:name],
          description: item_row[:description],
          price_cents: item_row[:price_cents],
          available: true
        )
        next unless @attach_media && item_row[:image]

        DemoMedia.attach_remote_postpro!(menu_item, :photo, seed: item_row[:image], preset: "random", width: 720, height: 540)
      end
    end

    def seed_tv
      TV_CHANNELS.each do |row|
        user = @users_by_username.fetch(row[:user])
        channel = upsert_tv_channel!(row, user)
        attach_tv_channel_media!(channel, row)
        seed_tv_videos!(channel, user, row[:videos])
      end
    end

    def upsert_tv_channel!(row, user)
      channel = Tv::Channel.find_or_initialize_by(slug: row[:slug])
      channel.assign_attributes(
        user: user,
        name: row[:name],
        description: row[:description],
        subscribers_count: channel.subscribers_count.to_i.positive? ? channel.subscribers_count : rand(120..2400)
      )
      channel.save!
      channel
    end

    def attach_tv_channel_media!(channel, row)
      return unless @attach_media

      DemoMedia.attach_remote_postpro!(channel, :avatar, seed: row[:avatar], preset: "random", width: 480, height: 480) unless channel.avatar.attached?
      DemoMedia.attach_remote_postpro!(channel, :banner, seed: row[:banner], preset: "random", width: 1280, height: 480) unless channel.banner.attached?
    end

    def seed_tv_videos!(channel, user, videos)
      Array(videos).each do |video_row|
        next if channel.videos.exists?(title: video_row[:title])

        video = Tv::Video.create!(
          user: user,
          channel: channel,
          title: video_row[:title],
          description: "Demo fra #{@city.name}.",
          status: "published",
          duration_seconds: video_row[:duration_seconds],
          views_count: video_row[:views_count],
          published_at: rand(2..45).days.ago
        )
        next unless @attach_media && video_row[:thumbnail]

        DemoMedia.attach_remote_postpro!(video, :thumbnail, seed: video_row[:thumbnail], preset: "random", width: 1280, height: 720)
      end
    end
  end
end
