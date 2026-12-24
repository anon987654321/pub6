# frozen_string_literal: true

Rails.application.routes.draw do
  get "changelog" => "shared/changelog#show", as: :changelog
  get "offline" => "rails/pwa#offline", as: :pwa_offline
  get ".well-known/assetlinks.json" => "rails/pwa#assetlinks", as: :pwa_assetlinks
  get ".well-known/apple-app-site-association" => "rails/pwa#apple_app_site_association", as: :pwa_apple_app_site_association
  get "internal/status" => "internal#status", as: :internal_status
  get "internal/version" => "internal#version", as: :internal_version
  get "sso/from_master" => "sso#from_master", as: :sso_from_master

  resource :session, only: %i[new create destroy] do
    # Passwordless sign-in. The mailer, the token generator and the columns
    # have existed since 20260709120000; the route the link pointed at never
    # did, so nothing could send one and nothing could consume one.
    get "magic", to: "sessions#magic", as: :magic
    post "magic", to: "sessions#request_magic", as: :request_magic
  end
  instance_eval(File.read(File.expand_path("../../__shared/config/routes/legal.rb", __dir__)))
  instance_eval(File.read(File.expand_path("../../__shared/config/routes/auth.rb", __dir__)))
  instance_eval(File.read(File.expand_path("../../__shared/config/routes/verification.rb", __dir__)))
  # Social stack (notifications/reactions/reports/fingerprint) needs tables bsdports
  # does not have. Opt in with BSDPORTS_SOCIAL=1 only after migrations land.
  if ENV["BSDPORTS_SOCIAL"] == "1"
    instance_eval(File.read(File.expand_path("../../__shared/config/routes/social.rb", __dir__)))
  end
  instance_eval(File.read(File.expand_path("../../__shared/config/routes/fleet.rb", __dir__)))
  resources :passwords, param: :token, only: %i[new create edit update]

  root "ports#index"

  resources :categories, only: %i[index show]
  resources :maintainers, only: %i[index show]
  resources :watches, only: :index

  # A port's markdown twin at the .md suffix the llms.txt convention names. The
  # id keeps the .md so this route stays distinct from resources#show; set_port
  # strips it before the lookup.
  get "ports/:id" => "ports#markdown", as: :port_markdown_md, constraints: { id: %r{[^/]+\.md} }

  # Plain-text twin of a port page for answer engines (Shared::AgentSurface).
  # The HTML page stays canonical; the twin names it in a Link header.
  get "ports/:id/markdown" => "ports#markdown", as: :port_markdown

  resources :ports, only: %i[index show] do
    member do
      get :explore
      post :watch
      delete :unwatch
      post :crossref_cves
      post :review
    end
    resources :comments, only: %i[create destroy]
  end

  # Plain-text index of the public surface for answer engines (https://llmstxt.org/).
  get "llms.txt" => "llms#show", as: :llms

  # IndexNow proves host ownership by serving its key at the root. The
  # constraint keeps this from swallowing llms.txt or robots.txt.
  get "/:key.txt" => "index_now_keys#show", as: :index_now_key,
                   constraints: { key: %r{[A-Za-z0-9-]{8,128}} }

  get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker
  get "up", to: "rails/health#show", as: :rails_health_check
  get "sitemap.xml" => "sitemaps#index", as: :sitemap
end
