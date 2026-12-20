# frozen_string_literal: true

module ApplicationHelper
  # The city this request is for, resolved from the domain by
  # Brgen::DomainRegistry (oshlo.no -> Oslo, lndon.uk -> London). Copy must
  # interpolate this rather than name a city: pages.home_title was the literal
  # string "Bergen", so every city domain rendered "Bergen - Brgen" no matter
  # which city the request had already resolved to.
  def city_name = Current.city_name

  def city_network_entries
    Brgen::DomainRegistry.city_network_entries
  end

  # What city navigation shows: network members whose apex has verified TLS.
  # Pending members stay in city_network_entries until DNS and certificates land.
  def live_city_network_entries
    Brgen::DomainRegistry.live_network_entries
  end

  def safe_http_link(label, url)
    safe_url = safe_http_url(url)
    return unless safe_url

    link_to label, safe_url, rel: "noopener noreferrer", target: "_blank"
  end

  def safe_http_url(url)
    uri = URI.parse(url.to_s.strip)
    return uri.to_s if uri.is_a?(URI::HTTP) && uri.host.present?

    nil
  rescue URI::InvalidURIError
    nil
  end

  # Keep the current vertical on configured city links. Parked cities have no link.
  def city_network_href(entry)
    return unless Brgen::DomainRegistry.live_network_domains.include?(entry.domain)

    vertical = active_vertical
    subdomain = Brgen::DomainRegistry.city_subdomain_for(vertical, entry) if vertical
    subdomain.present? ? "https://#{subdomain}.#{entry.domain}/" : "https://#{entry.domain}/"
  end

  def marketplace_subdomain
    Brgen::DomainRegistry::ENTRIES_BY_DOMAIN[Current.domain.to_s]&.marketplace_subdomain || "marketplace"
  end

  def marketplace_host
    "#{marketplace_subdomain}.#{Current.domain}"
  end

  def marketplace_root_url(**options)
    marketplace.root_url(
      subdomain: marketplace_subdomain,
      host: Current.domain,
      **options
    )
  end

  def brgen_ai_url
    Rails.application.config.x.master_web_url
  end

# Primary vertical navigation for the swiper. front → home feed; AI → the
# shared MASTER face; the rest are per-city verticals on subdomains.
#
# Operator order, 2026-08-29: front AI Playlist Marketplace Takeaway Messenger
# Maps TV. Eight entries, and the bar is now exactly those eight — dating,
# channels and sign up came off it. Channels stays in _mobile_chrome and sign
# up on the sign-in page; dating is reachable from a user's own profile and by
# its own host, and losing its bar entry was the operator's call knowing that.
#
# Each row is [slug, label, href], not [label, href]. The slug is what decides
# the active entry and what a test can name; the label is display text and now
# varies by locale, so comparing it to Current.subapp would have made the
# active underline appear only for readers whose language happened to match
# the token. Playlist is the host and the label; the slug stays `playlist` because
# that is what Current.subapp reports — the engine, its directory and its
# playlist_* tables all still carry that name. The public name moved on
# 2026-09-12 and the engine did not.
def brgen_nav_items
  domain = Current.domain
  [
    [ "front", nav_label("front"), main_app.root_path ],
    # live (the hyperlocal anonymous layer) is off this bar per operator, 2026-08-17.
    # The surface stays — its route, controller and rate limit are untouched, and
    # _mobile_chrome and nearby still link to it.
    [ "ai", nav_label("ai"), brgen_ai_url ],
    [ "playlist", nav_label("playlist"), "//playlist.#{domain}/" ],
    # nb keeps markedsplass, which is the name on the host itself; en reads
    # Marketplace. The 2026-08-17 note that argued for one Norwegian label in an
    # otherwise English bar is answered by the bar having no fixed language now.
    [ "marketplace", nav_label("marketplace"), "//#{marketplace_host}/" ],
    [ "takeaway", nav_label("takeaway"), "//#{marketplace_host}/food/" ],
    [ "messenger", nav_label("messenger"), "//messenger.#{domain}/" ],
    [ "maps", nav_label("maps"), "//maps.#{domain}/" ],
    [ "tv", nav_label("tv"), "//tv.#{domain}/" ],
  ]
end

# The bar's own label namespace, kept apart from nav.* so that renaming what
# the swiper calls a surface cannot move the wording in the mobile drawer or
# the footer, which name the same places for different readers.
def nav_label(slug) = t("nav.vertical.#{slug}")

# Which entry wears the rule. Current.subapp is a symbol on a vertical host and
# nil on the apex, where the surface is the front feed.
def nav_item_active?(slug) = slug == (active_vertical.to_s.presence || "front")

# The AI entry wears a "1" in the counter pill Messenger uses, as if a message were
# waiting: the operator's call (2026-11-06), so a new surface reads as something to
# open rather than as a "new!" label. Delete the slug and the pill disappears.
NAV_COUNTED_SLUGS = { "ai" => "1" }.freeze

def nav_item_badge(slug)
  return messenger_unread_badge if slug == "messenger"

  NAV_COUNTED_SLUGS[slug]
end

  # Unread direct messages for the signed-in reader, asked of the database once
  # per request however many surfaces show it: the layout's push badge, the
  # swiper's Messenger entry and the front page's own link all read this.
  def messenger_unread_total
    return 0 unless Current.user

    @messenger_unread_total ||= Conversation.unread_total_for(Current.user)
  end

  # The swiper's Messenger entry wears the count when there is one, in the counter
  # pill. 99+ keeps the pill from growing past its word.
  def messenger_unread_badge
    count = messenger_unread_total
    return unless count.positive?

    count > 99 ? "99+" : count.to_s
  end

  # Use mounted route proxies rather than guessing a vertical's host or path.
  def dot_primary_links(scope)
    case scope
    when :marketplace
      [ [ t("storefront.listings"), marketplace.root_path ], [ t("storefront.sell"), marketplace.new_listing_path ],
       [ t("storefront.cart"), marketplace.cart_path ], [ t("storefront.your_orders"), marketplace.orders_path ],
       [ t("storefront.restaurants"), marketplace_food.root_path ] ]
    when :takeaway
      food = active_vertical == :marketplace ? marketplace_food : takeaway
      [ [ t("storefront.restaurants"), food.root_path ], [ t("storefront.your_orders"), food.orders_path ] ]
    when :dating
      [ [ t("dating.discover"), dating.root_path ], [ t("dating.who_liked_you"), dating.likes_path ],
       [ t("dating.matches"), dating.matches_path ], [ t("nav.profile"), dating.profile_path ] ]
    when :playlist
      [ [ t("playlist.play"), playlist.root_path ], [ t("playlist.library"), playlist.playlists_path ],
       [ t("playlist.sets"), playlist.sets_path ], [ t("playlist.studio"), playlist.studio_path ] ]
    when :tv
      [ [ nav_label("tv"), tv.root_path ], [ t("tv.feed.title"), tv.feed_path ],
       [ t("tv.live_streams.title"), tv.live_streams_path ] ]
    when :maps
      [ [ t("maps.map"), maps.root_path ], [ t("maps.browse_list"), maps.places_path ] ]
    when :messenger
      [ [ t("nav.home"), brand_mark_href ], [ t("nav.nearby"), main_app.nearby_path ] ]
    else
      [ [ t("nav.home"), brand_mark_href ], [ t("nav.explore"), main_app.communities_path ],
       [ t("nav.new_post"), main_app.new_post_path ], [ nav_label("ai"), brgen_ai_url ], [ t("nav.nearby"), main_app.nearby_path ] ]
    end
  end

  def active_vertical
    Current.subapp || inferred_vertical_from_controller
  end

# Dark, on every surface — operator, 2026-12-08, choosing what readers had
# been seeing. The 2026-08-29 note here said light, but the theme toggle
# removed the attribute on connect, so the page painted light and then black;
# dark was the product people used. The toggle now keeps this value until a
# reader chooses, so nothing changes after first paint.
#
# The mechanism is the 2026-08-24 one: the theme belongs to the product, the
# OS gets no vote, and the layout writes an explicit data-theme, so the
# [data-theme="dark"] rules tuned for dark cards apply from the first frame.
# One value across all eight surfaces, so moving front → Playlist → Marketplace
# does not cross palettes.
#
# A reader who wants light still has it: the toggle swaps light and dark,
# writes localStorage, and _theme_bootstrap restores it before paint.
#
# A constant rather than a literal in the layout, because this is a product
# decision and a decision should have somewhere to live.
DEFAULT_SURFACE_THEME = "dark"

def surface_theme = DEFAULT_SURFACE_THEME

  # The mark is the brand and nothing else (operator, 2026-08-27): the city
  # name alone, never a TLD — the domain is an address, and the title and the
  # canonical link carry it. The nav identifies the active vertical; the mark
  # always links to the city.
  def brand_mark_fragments
    { label: Current.domain.to_s.split(".").first.presence || "brgen" }
  end

  # Origin-specific app identity without parsing an untrusted request host.
  def tenant_icon_path
    initial = brand_mark_fragments.fetch(:label).first
    "/tenant-icons/#{initial}.svg"
  end

  # Where the mark goes when you click it.
  #
  # main_app.root_path is "/" on every host, and on a vertical "/" is that
  # vertical — so the mark reading "dating.brgen.no" reloaded dating. On
  # markedsplass that was merely redundant, because its nav swiper carries
  # eleven other destinations. On dating it was a dead end: dating renders no
  # primary nav at all (operator, 2026-08-25), so the wordmark is the only
  # chrome on the page and it did not lead anywhere.
  #
  # The city apex is the honest target: it is the address the mark shows.
  def brand_mark_href
    return main_app.root_path unless vertical_surface?

    domain = Current.domain.presence
    return main_app.root_path if domain.blank?

    "#{request&.protocol || 'https://'}#{domain}/"
  end

  def home_feed_following?
    Brgen::HomeFeed.following?(feed: params[:feed])
  end

  def vertical_surface?
    active_vertical.present?
  end

  # Playlist is the public name; the slug stays `playlist`, which is what the engine
  # and Current.subapp report. The player owns the screen and carries its own
  # transport, so the vertical bar and the footer's list of surfaces come off it.
  # The wordmark still leads to the apex, and the apex lists every surface.
  def playlist_surface?
    active_vertical == :playlist
  end

  def body_surface_classes
    parts = []
    parts << "vertical_#{active_vertical}" if active_vertical
    parts << "auth_surface" if auth_surface?
    parts.join(" ")
  end

  # Sign-in / sign-up / password reset — chrome-light body (no tab bar, nearby, edge grips).
  def auth_surface?
    controller_path.in?(%w[sessions passwords users two_factor_setups])
  end

  def inferred_vertical_from_controller
    case controller_path
    when /\Amarketplace/ then :marketplace
    when /\Aplaylist/ then :playlist
    when /\Atakeaway/ then :takeaway
    when /\Atv/ then :tv
    when /\Adating/ then :dating
    when /\Amaps/ then :maps
    # Public IRC channels share messenger chrome (slate-indigo immersive).
    when /\Aconversations/, /\Amessages/, /\Atyping_indicators/, /\Achannels/ then :messenger
    else nil
    end
  end

  # Public href for a domain record. Vertical models use absolute subdomain URLs
  # so apex surfaces (activity, notifications) can open the right host.
  # Distinguishes "no branch claimed this class" from "the branch claimed it and
  # there is no link" — a Message with no conversation, a Dating::Profile that is
  # not yours. Both are nil, and only the first may fall through to
  # polymorphic_path.
  UNROUTED = Object.new.freeze

  def record_public_href(record)
    return if record.blank?

    domain = Current.domain.presence || (respond_to?(:request) ? request.host : nil) || "brgen.no"
    href = apex_href(record, domain)
    href = engine_href(record, domain) if href == UNROUTED
    return href unless href == UNROUTED

    polymorphic_path(record) if respond_to?(:polymorphic_path)
  rescue StandardError # scan: intentional — an unroutable record renders unlinked, which is the correct degradation
    nil
  end

  # The city apex: everything served from the host itself rather than a vertical.
  def apex_href(record, domain)
    case record
    when Event then main_app.event_url(record, host: domain)
    when Story then main_app.story_url(record, host: domain)
    when Post then main_app.post_path(record)
    when Community then main_app.community_path(record)
    when Comment then comment_href(record)
    when User then main_app.user_path(record)
    when Message then main_app.conversation_path(record.conversation_id)
    when Conversation
      record.channel? ? main_app.channel_path(record.slug) : main_app.conversation_path(record)
    when Follow
      main_app.user_path(record.follower_id)
    when Repost then main_app.post_path(record.post_id)
    when ModerationReport then main_app.admin_reports_path
    else UNROUTED
    end
  end

  # By key: a notification loads its comment but not what the comment is on, and
  # strict loading refused the read, so every reply linked to the writer's
  # profile instead of the thread.
  def comment_href(comment)
    anchor = "comment_#{comment.id}"
    case comment.commentable_type
    when "Post" then main_app.post_path(comment.commentable_id, anchor:)
    when "Event" then main_app.event_path(comment.commentable_id, anchor:)
    end
  end

  # What a marketplace notification is about, when it is not a page itself.
  def marketplace_followup_href(record, domain)
    host = { host: domain, subdomain: marketplace_subdomain }
    case record
    when Marketplace::SavedSearch then marketplace.saved_searches_url(**host)
    when Marketplace::Return then marketplace.order_url(record.order_id, **host)
    when Marketplace::Question then marketplace.listing_url(record.listing_id, **host)
    else UNROUTED
    end
  end

  # The mountable verticals, each on its own subdomain of the same city host.
  def engine_href(record, domain)
    case record
    when Marketplace::Listing
      marketplace.listing_url(record, host: domain, subdomain: marketplace_subdomain)
    when Marketplace::Store
      marketplace.shop_url(record.try(:slug) || record, host: domain, subdomain: marketplace_subdomain)
    when Marketplace::Deal
      marketplace.deal_url(record, host: domain, subdomain: marketplace_subdomain)
    when Marketplace::Order
      marketplace.order_url(record, host: domain, subdomain: marketplace_subdomain)
    when Takeaway::Restaurant
      marketplace_food.restaurant_url(record, host: domain, subdomain: marketplace_subdomain)
    when Takeaway::Order
      marketplace_food.order_url(record, host: domain, subdomain: marketplace_subdomain)
    when Place
      maps.place_url(record, host: domain, subdomain: "maps")
    when Dating::Match
      dating.matches_url(host: domain, subdomain: "dating")
    when Dating::Profile
      dating.profile_url(host: domain, subdomain: "dating") if record.user_id == Current.user&.id
    else media_href(record, domain)
    end
  end

  # tv and playlist, split off only because engine_href was over the length
  # ceiling with them in it.
  def media_href(record, domain)
    case record
    when Tv::Channel
      tv.channel_url(record, host: domain, subdomain: "tv")
    when Tv::Video
      tv.video_url(record, host: domain, subdomain: "tv")
    when Tv::Show
      ch = record.try(:channel) || record.try(:tv_channel)
      tv.channel_show_url(ch, record, host: domain, subdomain: "tv") if ch
    when Tv::LiveStream
      tv.live_stream_url(record, host: domain, subdomain: "tv")
    when Playlist::Set
      playlist.set_url(record, host: domain, subdomain: "playlist")
    when Playlist::Playlist
      playlist.playlist_url(record, host: domain, subdomain: "playlist")
    else marketplace_followup_href(record, domain)
    end
  end

  # Deep link for an ActivityEvent row (subject_type + subject_id).
  def activity_event_href(event)
    return if event.blank? || event.subject_type.blank? || event.subject_id.blank?

    # Reuse the subject a batch loader already fetched (ActivityEvent
    # .for_city_home); only fall back to a lookup when the event arrived from
    # somewhere that did not preload one.
    record = event.activity_subject if event.respond_to?(:activity_subject)
    if record.nil?
      klass = event.subject_type.to_s.safe_constantize
      return unless klass

      record = klass.find_by(id: event.subject_id)
    end
    record_public_href(record)
  end

  def activity_event_title(event)
    return "" if event.blank?

    record = event.activity_subject if event.respond_to?(:activity_subject)
    if record.nil? && event.subject_type.present?
      record = event.subject_type.to_s.safe_constantize&.find_by(id: event.subject_id)
    end
    name = record.try(:title).presence || record.try(:name).presence
    return name if name.present?

    key = event.event_name.to_s.underscore
    I18n.t("activity.#{key}", default: key.tr("_", " ").capitalize)
  end

  def activity_event_vertical(event)
    key = event.source_vertical.to_s
    return "" if key.blank?

    I18n.t("activity.verticals.#{key}", default: key)
  end

  # Deep link for a Notification — prefers notifiable, then source_*, then kind.
  def notification_href(notification)
    return if notification.blank?

    domain = Current.domain.presence || (respond_to?(:request) ? request.host : nil) || "brgen.no"

    case notification.kind.to_s
    when "match"
      return dating.matches_url(host: domain, subdomain: "dating")
    when "follow"
      return main_app.user_path(notification.actor) if notification.actor
    when "message"
      if notification.notifiable.is_a?(Message)
        return main_app.conversation_path(notification.notifiable.conversation)
      elsif notification.notifiable.is_a?(Conversation)
        return record_public_href(notification.notifiable)
      end
    end

    href = record_public_href(notification.notifiable)
    return href if href.present?

    if notification.respond_to?(:source_type) && notification.source_type.present?
      klass = notification.source_type.to_s.safe_constantize
      src = klass&.find_by(id: notification.source_id)
      href = record_public_href(src)
      return href if href.present?
    end

    main_app.user_path(notification.actor) if notification.actor
  rescue StandardError # scan: intentional — an actor without a route renders unlinked
    nil
  end

  POSTPRO_PRESETS = PostproJob::VALID_PRESETS.freeze

  def media_polish_classes(attachment)
    return "" if attachment.blank?
    return "" if attachment.respond_to?(:attached?) && !attachment.attached?

    name = attachment.filename.to_s.downcase
    classes = []
    classes << "postpro_grade" if POSTPRO_PRESETS.any? { |preset| name.include?("_#{preset}") }
    classes << "replicate_hero" if name.match?(/masterpiece|replicate|flux|selfie/)
    classes.join(" ")
  end

  def tv_media_image_classes(attachment)
    [ "tv_media_image", media_polish_classes(attachment) ].compact_blank.join(" ")
  end
end
