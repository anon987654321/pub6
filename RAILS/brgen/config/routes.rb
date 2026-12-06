# frozen_string_literal: true

require "brgen/domain_registry"
require "brgen/demo_mode"

Rails.application.routes.draw do
  get "changelog" => "shared/changelog#show", as: :changelog
  get "offline" => "rails/pwa#offline", as: :pwa_offline
  get ".well-known/assetlinks.json" => "rails/pwa#assetlinks", as: :pwa_assetlinks
  get ".well-known/apple-app-site-association" => "rails/pwa#apple_app_site_association", as: :pwa_apple_app_site_association
  get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  get "manifest.json" => "rails/pwa#manifest"
  get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker
  # Browsers often request the .js suffix; 422/HTML here breaks SW registration.
  get "service-worker.js" => "rails/pwa#service_worker"
  post "share" => "posts#share", as: :share_post

  # Referral tokens are dot-separated base64url: format: false keeps one segment.
  post "referral_splinters" => "referral_splinters#create", as: :referral_splinters
  get "referral_splinters/:token" => "referral_splinters#show",
      as: :referral_splinter, format: false, constraints: { token: %r{[^/]+} }
  post "referral_splinters/:token/redeem" => "referral_splinters#redeem",
      as: :redeem_referral_splinter, format: false, constraints: { token: %r{[^/]+} }
  resources :share_drafts, only: %i[show destroy] do
    member { post :publish }
  end

  # Loopback-only (shared secret, not subdomain-constrained): MASTER calls by IP:port.
  get "internal/status" => "internal#status", as: :internal_status
  get "internal/version" => "internal#version", as: :internal_version
  post "internal/dilla_publish" => "internal#dilla_publish", as: :internal_dilla_publish
  get "sso/from_master" => "sso#from_master", as: :sso_from_master

  post   "users/:user_id/block" => "blocks#create",  as: :block_user
  delete "users/:user_id/block" => "blocks#destroy", as: :unblock_user

  post   "communities/:community_id/join" => "community_memberships#create",  as: :join_community
  delete "communities/:community_id/join" => "community_memberships#destroy", as: :leave_community

  patch "account/notifications" => "account_notification_preferences#update", as: :account_notification_preferences
  patch "account/language" => "account_languages#update", as: :account_language

  get "welcome" => "welcome#show", as: :welcome_start

  get "tags/:name" => "hashtags#show", as: :hashtag, constraints: { name: /[A-Za-z0-9_]+/ }

  get    "saved" => "bookmarks#index", as: :saved
  post   "posts/:post_id/bookmark" => "bookmarks#create",  as: :bookmark_post
  delete "posts/:post_id/bookmark" => "bookmarks#destroy", as: :unbookmark_post

  instance_eval(File.read(File.expand_path("../../__shared/config/routes/legal.rb", __dir__)))

  jobs_constraint = lambda { |request|
    session_id = request.cookie_jar.signed[:session_id]
    session_id.present? && ::Session.exists?(id: session_id)
  }

  TV_SUBDOMAINS = Brgen::DomainRegistry::TV_SUBDOMAINS
  DATING_SUBDOMAINS = Brgen::DomainRegistry::DATING_SUBDOMAINS
  RADIO_SUBDOMAINS = Brgen::DomainRegistry::RADIO_SUBDOMAINS
  TAKEAWAY_SUBDOMAINS = Brgen::DomainRegistry::TAKEAWAY_SUBDOMAINS
  MARKETPLACE_SUBDOMAINS = Brgen::DomainRegistry::MARKETPLACE_SUBDOMAINS
  MAPS_SUBDOMAINS = Brgen::DomainRegistry::MAPS_SUBDOMAINS
  MESSENGER_SUBDOMAINS = Brgen::DomainRegistry::MESSENGER_SUBDOMAINS

  resource :session, only: %i[new create destroy] do
    # Passwordless sign-in: the mailer, token and columns already exist here.
    get  "magic", to: "sessions#magic", as: :magic
    post "magic", to: "sessions#request_magic", as: :request_magic
  end
  resources :passwords, param: :token, only: %i[new create edit update]
  %w[auth email_verification verification billing].each do |shared|
    instance_eval(File.read(File.expand_path("../../__shared/config/routes/#{shared}.rb", __dir__)))
  end
  post "fingerprint" => "fingerprints#create"
  instance_eval(File.read(File.expand_path("../../__shared/config/routes/fleet.rb", __dir__)))
  resources :activity_events, only: :index
  instance_eval(File.read(File.expand_path("../../__shared/config/routes/social.rb", __dir__)))
  # Following a notification marks it read on the way to what it is about.
  resources :notifications, only: [] do
    member { get :open }
  end

  namespace :admin do
    resources :reports, only: %i[index update]
    resources :business_verifications, only: %i[index update]
  end

  # A business owner asks for the verified badge; kind is store or restaurant.
  get  "business_verifications/:kind/:business_id/new" => "business_verifications#new", as: :new_business_verification
  post "business_verifications/:kind/:business_id" => "business_verifications#create", as: :business_verifications

  # Declared above resources :posts so "since" is not read as a post slug, and
  # above the shallow /posts/:id route that once took /posts/new as an id.
  get "posts/since" => "post_catch_ups#feed", as: :posts_since
  get "posts/:post_id/comments/since" => "post_catch_ups#comments", as: :post_comments_since
  resources :posts do
    resources :comments, shallow: true, only: %i[create destroy]
    resource :vote, only: [ :create ], controller: "votes"
    # POST toggles: the action Stimulus controller only ever sends POST.
    resource :repost, only: [ :create ], controller: "reposts"
  # A crosspost is the same content in a second community with its own thread, not a boost.
    resources :crossposts, only: [ :create ]
  end

  # ActivityPub: each city is its own origin, so an actor resolves against the requested host.
  get ".well-known/webfinger" => "well_known#webfinger", as: :webfinger
  get ".well-known/nodeinfo" => "well_known#nodeinfo_index"
  get "nodeinfo/2.1" => "well_known#nodeinfo", as: :nodeinfo
  # One POST per instance rather than one per follower.
  post "inbox" => "fediverse/inboxes#create", as: :shared_inbox
  get  "users/:username/outbox" => "fediverse/actors#outbox",    as: :actor_outbox
  post "users/:username/inbox" => "fediverse/inboxes#create",   as: :actor_inbox
  # The actor document shares its URL with the HTML profile; only Accept tells them apart.
  activitypub_request = lambda do |request|
    request.headers["Accept"].to_s.match?(%r{application/(activity|ld)\+json})
  end
  get "users/:username/followers" => "fediverse/actors#followers", as: :actor_followers,
                                      constraints: activitypub_request
  get "users/:username" => "fediverse/actors#show", as: :actor, constraints: activitypub_request
  # The browser's follower list shares the path above and is matched after it.
  get "users/:id/followers" => "follow_lists#followers", as: :user_followers
  get "users/:id/following" => "follow_lists#following", as: :user_following

  # Following out. The inbound half arrives at the inbox above.
  resources :fediverse_follows, only: %i[index create destroy], controller: "fediverse/follows", param: :uri

  # Stories delete themselves after 24h; `alive` hides an expired one from every
  # surface whether or not the sweep has run yet.
  resources :stories, only: %i[index show new create destroy] do
    # A reply is a DM carrying the story it answers, so it outlives the story.
    resources :replies, only: [ :create ], controller: "story_replies"
  end

  # Cancelling is a member-facing state change, not a delete: people have it in
  # their calendar. RSVP is nested because it only exists against an event.
  resources :events do
    member do
      post :rsvp, to: "event_rsvps#create"
      patch :cancel
    end
    resources :comments, shallow: true, only: %i[create destroy]
  end

  resources :communities do
    # This community's moderators work this queue; admin/reports spans the whole app.
    resources :moderation, only: %i[index update], controller: "communities/moderation"
    resources :moderators, only: %i[index create destroy], controller: "communities/moderators"
    # Scoped to this community: a community moderator silencing someone
    # site-wide is not a lever that should exist.
    resources :bans, only: %i[index create destroy], controller: "communities/bans"
    # The community's own reference pages, readable by whoever reads the
    # community and written by its moderators.
    resources :wiki, only: %i[index show new create edit update], controller: "communities/wiki" do
      member { post :revert }
    end
    resources :posts, shallow: true do
      resources :comments, shallow: true, only: %i[create destroy] do
        resources :comments, shallow: true, only: %i[create destroy], as: :replies
      end
      resource :vote, only: [ :create ], controller: "votes"
      resource :repost, only: [ :create ], controller: "reposts"
    end
  end
  patch "drafts/:id", to: "drafts#update", as: :draft

  # edit/update: the author rewrites a comment within Comment::EDIT_WINDOW.
  resources :comments, only: %i[create edit update destroy] do
    resource :vote, only: [ :create ], controller: "votes"
    resources :comments, only: [ :create ], as: :replies
    member do
      post :generate_summary
      # A moderator of the post's community takes the comment down.
      patch :remove
    end
  end

  resources :users, only: %i[show new create edit update] do
    # A collection route, so it is matched before /users/:id reads it as an id.
    get :username_availability, on: :collection
    member do
      post :follow, to: "follows#create"
      delete :unfollow, to: "follows#destroy"
      get :avatar, to: "avatars#show"
    end
    resources :conversations, only: [ :create ]
  end

  # "Message me". Short on purpose: it is typed into a phone or read off a screen.
  get "i/:token" => "invites#show", as: :invite

  resources :conversations, only: %i[index new show update] do
    member { post :invite_master }
    # Search over the reader's own threads; ?conversation_id= narrows it to one.
    collection { get :search }
    # index is the history page above the cursor, update a bounded edit, and
    # destroy an unsend that keeps the row so replies are not orphaned.
    resources :messages, only: %i[index create update destroy] do
      member { post :forward; get :forward_to }
    end
    resources :typing_indicators, only: [ :create ]
    resource :presence, only: %i[create destroy]
    resource :pin, only: %i[create destroy], controller: "conversation_pins"
    resource :mute, only: %i[create destroy], controller: "conversation_mutes"
    resource :archive, only: %i[create destroy], controller: "conversation_archives"
    resource :request, only: %i[create destroy], controller: "conversation_requests"
  end

  # A group DM is a Conversation with a name and no slug; a #channel has a slug.
  # Rename lives here; conversations#update owns the setting they all share.
  resources :groups, only: %i[new create update], controller: "group_conversations" do
    resources :members, only: %i[new create destroy], controller: "group_members"
  end

  # Every vertical is a mountable engine, mounted at the top level with the
  # constraints: keyword — Rails registers the `as:` mounted-helper proxy only
  # for a top-level mount; nesting in constraints(subdomain:) drops it.
  mount Tv::Engine, at: "/", as: "tv", constraints: { subdomain: TV_SUBDOMAINS }
  mount Dating::Engine, at: "/", as: "dating", constraints: { subdomain: DATING_SUBDOMAINS }
  mount Playlist::Engine, at: "/", as: "playlist", constraints: { subdomain: RADIO_SUBDOMAINS }
  # Food ordering belongs to Marketplace. The engine keeps its proven Takeaway
  # name and tables but serves /food on the localized marketplace host.
  mount Takeaway::Engine, at: "/food", as: "marketplace_food", constraints: { subdomain: MARKETPLACE_SUBDOMAINS }
  # Legacy takeaway.<city> links keep resolving until clients move to /food.
  mount Takeaway::Engine, at: "/", as: "takeaway", constraints: { subdomain: TAKEAWAY_SUBDOMAINS }
  mount Marketplace::Engine, at: "/", as: "marketplace", constraints: { subdomain: MARKETPLACE_SUBDOMAINS }
  # Maps stays a host model (Place); the vertical serves the map surfaces.
  mount Maps::Engine, at: "/", as: "maps", constraints: { subdomain: MAPS_SUBDOMAINS }

  constraints(subdomain: MESSENGER_SUBDOMAINS) do
    root "conversations#index", as: :messenger_root
    resources :conversations, only: %i[show update create] do
      resources :messages, only: %i[index create]
      resources :typing_indicators, only: %i[create]
      resource :presence, only: %i[create destroy]
      resource :pin, only: %i[create destroy], controller: "conversation_pins"
      resource :mute, only: %i[create destroy], controller: "conversation_mutes"
      resource :archive, only: %i[create destroy], controller: "conversation_archives"
      resource :request, only: %i[create destroy], controller: "conversation_requests"
    end
  end

  # TradeDoubler Conversions API postback (not marketplace-scoped).
  post "webhooks/tradedoubler" => "webhooks/tradedoubler#create", as: :webhooks_tradedoubler
  post "webhooks/stripe" => "webhooks/stripe#create", as: :webhooks_stripe
  post "webhooks/vipps" => "webhooks/vipps#create", as: :webhooks_vipps

  # Partner click redirect (last-click attribution for local programs).
  get "p/:token" => "partner/clicks#show", as: :partner_click

  # The partner program index also serves the main city domain.
  namespace :partner do
    resources :programs, only: %i[index show new create edit update] do
      resources :memberships, only: :create
    end
    resources :memberships, only: :show
  end

  resources(:email_subscriptions, only: %i[show create update destroy], param: :token) { post :one_click, on: :member }
  get "confirm_email/:token" => "email_subscriptions#confirm", as: :confirm_email_subscription

  constraints(jobs_constraint) { mount SolidQueue::Engine, at: "/admin/jobs" }

  patch "location" => "locations#update", as: :location
  resources :push_subscriptions, only: %i[create destroy]
  resources :native_push_tokens, only: %i[create destroy], param: :token
  get "nearby" => "nearby#index", as: :nearby
  get "nearby/room" => "nearby#room", as: :nearby_room
  get "nearby/widget" => "nearby#widget", as: :nearby_widget
  post "nearby" => "nearby#create"
  # Chatroulette-style random pairing: one ask, one stranger, one conversation.
  # Guests play - the ask is the consent.
  resources :encounters, only: %i[create destroy]
  # The waiting view posts DELETE to the collection: the controller closes every
  # waiting row the visitor owns, not one member.
  delete "encounters" => "encounters#destroy"
  get "encounters/waiting" => "encounters#waiting", as: :waiting_encounters
  # /live is public and linked from /nearby and the city home, so it redirects to
  # the room rather than disappearing; #room sends an unlocated visitor back.
  get "live" => redirect("/nearby/room"), as: :live
  resources :channels, only: %i[index show], param: :slug
  get "search" => "search#index", as: :global_search
  delete "search/recent" => "search#clear_recent", as: :clear_recent_searches
  get "sitemap.xml" => "sitemaps#index", as: :sitemap
  get "robots.txt" => "robots#show", as: :robots

  root "home#index"
  get "up" => "rails/health#show", as: :rails_health_check
end
