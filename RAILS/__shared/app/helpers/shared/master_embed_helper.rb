# frozen_string_literal: true

require "uri"

module Shared
  module MasterEmbedHelper
    # Keep full-page links separate from the credential-free preview.
    # Legacy keyword arguments remain accepted by existing callers.
    def master_web_url(autostart: false, embed: false)
      base = Rails.application.config.x.master_web_url.to_s
      if master_preview_enabled?
        native = Rails.application.config.x.master_web_preview_url.to_s.strip
        base = native unless native.empty?
      end
      return base unless autostart || embed

      uri = URI.parse(base)
      if embed && master_preview_enabled?
        uri.path = "/preview"
        uri.query = nil
        uri.fragment = nil
        return uri.to_s
      end

      q = URI.decode_www_form(String(uri.query))
      q << %w[autostart 1] if autostart
      q << %w[embed 1] if embed
      uri.query = URI.encode_www_form(q)
      uri.to_s
    rescue URI::InvalidURIError
      base
    end

    def master_preview_enabled? = Rails.application.config.x.master_web_preview == true

    def master_embed_title
      @master_embed_title.presence ||
        (respond_to?(:t) ? t("master.embed_heading", default: t("master.title", default: "AI")) : "AI")
    end
  end
end
