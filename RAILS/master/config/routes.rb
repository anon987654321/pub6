# frozen_string_literal: true

Rails.application.routes.draw do
  root "face#serve"
  get "about", to: "face#serve"
  get "about/nb", to: "face#serve"
  get "preview", to: "face#serve"
  get "offline", to: "face#serve"
  get "manifest.webmanifest", to: "face#serve", format: false
  get "icon.svg", to: "face#serve", format: false
  get "worker.js", to: "face#serve", format: false
  get "particles.js", to: "face#serve", format: false
  get "speech.js", to: "face#serve", format: false
  get "dot_navigation.js", to: "face#serve", format: false
  get "fonts/JetBrainsMonoNerdFont-Regular.woff2", to: "face#serve", format: false
  get "up", to: "face#serve"
  post "session", to: "face#serve"
  post "turn", to: "face#serve"
  get "ingress/health", to: "face#serve"
  post "ingress/webhook/rails_master", to: "face#serve"
  # Keep the runtime's JSON error and security headers for unknown paths.
  match "*path", to: "face#serve", via: :all, format: false
end
