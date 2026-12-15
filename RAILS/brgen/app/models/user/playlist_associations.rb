# frozen_string_literal: true

class User
  module PlaylistAssociations
    extend ActiveSupport::Concern

    included do
      has_many :playlist_listens, class_name: "Playlist::Listen", dependent: :destroy
      has_many :playlist_playlists, class_name: "Playlist::Playlist", dependent: :destroy
      has_many :playlist_sets, class_name: "Playlist::Set", dependent: :destroy
      has_many :playlist_playlist_tracks, class_name: "Playlist::PlaylistTrack", dependent: :destroy
      has_many :playlist_set_tracks, class_name: "Playlist::SetTrack", dependent: :destroy
      has_many :playlist_collaborations, class_name: "Playlist::Collaboration", dependent: :destroy
      has_many :playlist_likes, class_name: "Playlist::Like", dependent: :destroy
      has_many :playlist_dilla_sketches, class_name: "Playlist::DillaSketch", dependent: :destroy
      has_many :playlist_hosted_parties, class_name: "Playlist::ListeningParty", foreign_key: :host_id,
               dependent: :destroy, inverse_of: :host
      has_many :playlist_party_messages, class_name: "Playlist::PartyMessage", dependent: :destroy
      has_many :playlist_timestamped_comments, class_name: "Playlist::TimestampedComment", dependent: :destroy
      # A track sits in other people's playlists, so it stays without an owner.
      has_many :playlist_tracks, class_name: "Playlist::Track", dependent: :nullify
      has_many :playlist_audio_versions, class_name: "Playlist::AudioVersion", dependent: :nullify
    end
  end
end
