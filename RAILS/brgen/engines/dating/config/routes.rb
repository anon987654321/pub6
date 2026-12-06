# frozen_string_literal: true

# Drawn on the isolated engine: helpers here are unprefixed, tv.* comes from
# the host, which mounts this engine under constraints(subdomain:
# DATING_SUBDOMAINS) — see brgen config/routes.rb.
Dating::Engine.routes.draw do
  root "home#index"
  get "next" => "home#next", as: :next
  resources :path_crossings, only: :index do
    collection { post :locate }
  end
  resource :profile, only: %i[show new create edit update] do
    # Three answers, because a profile answering eight is a bio in disguise.
    resources :prompts, only: %i[create destroy]
  end
  # index is "who liked you" — a different decision from the deck, so a
  # different page rather than folded into it.
  resources :likes, only: %i[index create]
  resources :dislikes, only: :create
  resource :rewind, only: :create, controller: "rewinds"
  resources :matches, only: %i[index destroy]
  # Proof that the person in the photos is the one holding the phone. index and
  # update are the reviewer's; new and create are the profile owner's.
  resources :verifications, only: %i[index new create update]
  # A short list for today, instead of a deck with no bottom.
  resources :picks, only: :index
end
