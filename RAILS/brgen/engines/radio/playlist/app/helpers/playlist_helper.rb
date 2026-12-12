# frozen_string_literal: true

module PlaylistHelper
  YOUTUBE_ID = /
    (?:youtube\.com\/(?:watch\?v=|embed\/|shorts\/)|youtu\.be\/)
    ([\w-]{11})
  /x

  # lead_artist's curated references open the queue, ahead of everything else.
  def radio_tunnel_catalog(lead_artist: nil, operator_station: false)
    if operator_station
      return [{ title: "SoundCloud", artist: "Johann", id: "operator-soundcloud", soundcloud_url: "https://soundcloud.com/test-account-887027088" }]
    end

    catalog = radio_tunnel_queue
    return catalog if lead_artist.blank?

    local = catalog.select { |t| t[:src] && t[:artist] == lead_artist }
    return (local + catalog).uniq { |t| t[:id] || t[:src] }.first(64) if local.any?

    lead = Brgen::RadioBergenManifest.youtube_tracks.select { |t| t[:artist] == lead_artist }
    (lead + catalog).uniq { |t| t[:id] || t[:src] }.first(64)
  end

  def radio_tunnel_queue
    # After the archive import, the exact curated order becomes the queue.
    # Same-origin Active Storage lets the tunnel analyse real audio, not a
    # guessed spectrum from a cross-origin iframe.
    curated = radio_bergen_curated_local_tracks
    return curated if curated.any?

    # Before that import, retain the existing external-reference radio.
    manifest = radio_interleave(Brgen::RadioBergenManifest.youtube_tracks, Brgen::RadioBergenManifest.whyp_tracks)
    hosted = Playlist::Track.publicly_visible.unexpired
      .where(source_type: %w[youtube direct])
      .where.not(source_url: [ nil, "" ])
      .limit(8)
      .filter_map { |track| radio_track_from_source(track) }

    catalog = (manifest + hosted).uniq { |t| t[:id] || t[:src] }
    catalog = radio_tunnel_fallback_tracks if catalog.empty?
    catalog.first(64)
  end

  def radio_bergen_curated_local_tracks
    name = Brgen::RadioBergenManifest.curated_playlist_name
    expected_count = Brgen::RadioBergenManifest.curated_tracks.size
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

    playlist.playlist_tracks.map do |row|
      track = row.track
      {
        title: track.title,
        artist: track.artist.presence || "Radio Bergen",
        id: "local-#{track.id}",
        src: Playlist::Engine.routes.url_helpers.audio_hosted_track_path(track),
        artwork: (main_app.url_for(track.artwork) if track.artwork.attached?),
      }.compact
    end
  end

  # The operator's whyp.it uploads every other track after the opener, not
  # queued behind every YouTube reference an hour and a half in.
  def radio_interleave(references, whyp)
    opener, *rest = references
    [ opener, *whyp.zip(rest).flatten, *rest.drop(whyp.size) ].compact
  end

  def radio_tunnel_fallback_tracks
    [
      { title: "Microphone Master", id: "9EGHwkDix78", artist: "J Dilla" },
      { title: "In Space", id: "vO2nWXCVt6o", artist: "J Dilla" },
      { title: "Get It Together", id: "t6T-Q6HMbEo", artist: "Slum Village" },
    ]
  end

  def radio_archaeology_lines
    Brgen::RadioBergenManifest.archaeology_lines
  end

  def radio_track_from_source(track)
    id = youtube_id_from_url(track.source_url)
    return unless id

    { title: track.title, id: id, artist: track.artist.presence || "Brgen" }
  end

  def youtube_id_from_url(url)
    match = url.to_s.match(YOUTUBE_ID)
    match&.[](1)
  end
end
