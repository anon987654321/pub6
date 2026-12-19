# frozen_string_literal: true

# dilla.html inside the playlist app. Its one source is STUDIO/dilla; a release carries a copy in
# dilla_public, because production holds the app and not the whole repository.
class Playlist::StudioController < Playlist::BaseController
  allow_unauthenticated_access

  # The page is one self-contained file with its scripts inside it, so it has its
  # own policy: nothing from outside, and only the playlist app may frame it.
  MACHINE_POLICY = "default-src 'self'; script-src 'self' 'unsafe-inline' 'unsafe-eval' blob:; worker-src 'self' blob:; " \
                   "style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; media-src 'self' data: blob:; " \
                   "connect-src 'self' blob: data:; object-src 'none'; base-uri 'none'; frame-ancestors 'self'"

  def show
    @playlists = Playlist::Playlist.city_trending(Current.city_record).includes(:user).limit(8)
    render "playlist/playlists/visualizer", locals: { studio_open: true }
  end

  def machine
    request.content_security_policy = false
    response.headers["Content-Security-Policy"] = MACHINE_POLICY
    response.headers["X-Robots-Tag"] = "noindex"
    send_source "dilla.html", "text/html"
  end

  def sounds
    send_source "data/dilla.json", "application/json"
  end

  private

  def send_source(name, type)
    file = self.class.source.join(name)
    return head :service_unavailable unless file.file?

    expires_in 1.hour, public: true
    send_file file, type:, disposition: "inline" if stale?(last_modified: file.mtime, public: true)
  end

  def self.source
    released = Rails.root.join("dilla_public")
    released.directory? ? released : Rails.root.join("../../STUDIO/dilla")
  end
end
