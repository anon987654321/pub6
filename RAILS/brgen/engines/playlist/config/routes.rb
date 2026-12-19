# frozen_string_literal: true

# Drawn on the isolated engine (helpers unprefixed here, playlist.* from the host).
# Host mounts under constraints(subdomain: PLAYLIST_SUBDOMAINS) — see brgen config/routes.rb.
Playlist::Engine.routes.draw do
    # Both public hosts use the same live Rails player.
    root to: "playlists#visualizer"
    get "visualizer", to: "playlists#visualizer", as: :visualizer
    # dilla.html, the music machine, as the playlist app's second view; its page asks for its
    # sounds one level up, at /data/dilla.json.
    get "studio", to: "studio#show", as: :studio
    get "studio/machine", to: "studio#machine", as: :studio_machine
    get "data/dilla", to: "studio#sounds", format: "json"
    resources :playlists do
      member do
        get :embed
        get :analytics
      end
      resources :imports, only: :create
      resources :tracks, only: %i[create update destroy]
      resources :collaborations, only: %i[create destroy]
      resources :dilla_sketches, only: %i[create update destroy] do
        member { post :render_audio }
      end
    end
    resources :sets do
      resources :tracks, only: %i[create destroy]
      resources :collaborations, only: %i[create destroy]
      resources :dilla_sketches, only: %i[create update destroy] do
        member { post :render_audio }
      end
      resource :like, only: %i[create destroy]
      resource :listening_party, only: %i[create show update destroy], controller: "listening_parties" do
        resources :party_messages, only: :create
      end
    end
    resources :listens, only: :create
    resources :timestamped_comments, only: :create
    resources :hosted_tracks do
      member do
        get :audio
        get "versions/:version_id/audio", action: :version_audio, as: :version_audio
      end
    end
end
