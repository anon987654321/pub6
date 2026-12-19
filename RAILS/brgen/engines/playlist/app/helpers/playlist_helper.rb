# frozen_string_literal: true

module PlaylistHelper
  # A moment in a track the way the player writes it: 1:23, not 83.0.
  def track_moment(seconds) = format("%d:%02d", *seconds.to_i.divmod(60))

  YOUTUBE_ID = /
    (?:youtube\.com\/(?:watch\?v=|embed\/|shorts\/)|youtu\.be\/)
    ([\w-]{11})
  /x

  # lead_artist's curated references open the queue, ahead of everything else.
  def playlist_tunnel_catalog(lead_artist: nil, operator_station: false)
    if operator_station
      # Only the configured operator's explicitly published originals are admitted.
      # A display name alone is not proof of authorship.
      return operator_local_tracks.first(63) + [ { title: "SoundCloud", artist: "Johann", id: "operator-soundcloud", soundcloud_url: "https://soundcloud.com/test-account-887027088" } ]
    end

    catalog = playlist_tunnel_queue
    return catalog if lead_artist.blank?

    local = catalog.select { |t| t[:src] && t[:artist] == lead_artist }
    return (local + catalog).uniq { |t| t[:id] || t[:src] }.first(64) if local.any?

    lead = Brgen::PlaylistBergenManifest.youtube_tracks.select { |t| t[:artist] == lead_artist }
    (lead + catalog).uniq { |t| t[:id] || t[:src] }.first(64)
  end

  def operator_local_tracks
    email = ENV["PLAYLIST_BERGEN_OWNER_EMAIL"].presence
    return [] unless email

    owner = User.find_by(email_address: email)
    return [] unless owner && owner.deleted_at.nil? && owner.deletion_scheduled_at.nil?

    playlist = Playlist::Playlist.public_playlists
      .where(user: owner, name: "Playlist — Originals")
      .includes(playlist_tracks: { track: [ :user, { audio_file_attachment: :blob }, { artwork_attachment: :blob } ] })
      .order(:id).first
    return [] unless playlist

    playlist.playlist_tracks.filter_map do |row|
      track = row.track
      next unless track.user_id == owner.id && track.playable_by?(nil) && track.audio_file.attached?

      playlist_local_track(track)
    end
  end

  def playlist_tunnel_queue
    # After the archive import, the exact curated order becomes the queue.
    # Same-origin Active Storage lets the tunnel analyse real audio, not a
    # guessed spectrum from a cross-origin iframe.
    curated = playlist_bergen_curated_local_tracks
    return curated if curated.any?

    # Before that import, retain the existing external-reference playlist.
    manifest = playlist_interleave(Brgen::PlaylistBergenManifest.youtube_tracks, Brgen::PlaylistBergenManifest.whyp_tracks)
    hosted = Playlist::Track.publicly_visible.unexpired
      .where(source_type: %w[youtube direct])
      .where.not(source_url: [ nil, "" ])
      .limit(8)
      .filter_map { |track| playlist_track_from_source(track) }

    catalog = (manifest + hosted).uniq { |t| t[:id] || t[:src] }
    catalog = playlist_tunnel_fallback_tracks if catalog.empty?
    catalog.first(64)
  end

  def playlist_bergen_curated_local_tracks
    name = Brgen::PlaylistBergenManifest.curated_playlist_name
    expected_count = Brgen::PlaylistBergenManifest.curated_tracks.size
    return [] if name.blank? || expected_count.zero?

    playlist = Playlist::Playlist.public_playlists
      .where(name: name)
      .includes(:user, playlist_tracks: { track: [ :user, { audio_file_attachment: :blob }, { artwork_attachment: :blob } ] })
      .order(:id)
      .detect do |candidate|
        rows = candidate.playlist_tracks.to_a
        candidate.user.present? && candidate.user.deleted_at.nil? && candidate.user.deletion_scheduled_at.nil? &&
          rows.size == expected_count && rows.all? { |row| row.track.playable_by?(nil) && row.track.audio_file.attached? }
      end
    return [] unless playlist

    playlist.playlist_tracks.map { |row| playlist_local_track(row.track) }
  end

  def playlist_local_track(track)
    {
      title: track.title,
      artist: track.artist.presence || "Playlist Bergen",
      id: "local-#{track.id}",
      src: Playlist::Engine.routes.url_helpers.audio_hosted_track_path(track),
      artwork: (main_app.url_for(track.artwork) if track.artwork.attached?),
    }.compact
  end

  # The operator's whyp.it uploads every other track after the opener, not
  # queued behind every YouTube reference an hour and a half in.
  def playlist_interleave(references, whyp)
    opener, *rest = references
    [ opener, *whyp.zip(rest).flatten, *rest.drop(whyp.size) ].compact
  end

  def playlist_tunnel_fallback_tracks
    [
      { title: "Microphone Master", id: "9EGHwkDix78", artist: "J Dilla" },
      { title: "In Space", id: "vO2nWXCVt6o", artist: "J Dilla" },
      { title: "Get It Together", id: "t6T-Q6HMbEo", artist: "Slum Village" },
    ]
  end

  def playlist_track_from_source(track)
    id = youtube_id_from_url(track.source_url)
    return unless id

    { title: track.title, id: id, artist: track.artist.presence || "Brgen" }
  end

  def youtube_id_from_url(url)
    match = url.to_s.match(YOUTUBE_ID)
    match&.[](1)
  end
end
