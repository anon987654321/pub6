# frozen_string_literal: true

class AddPlayingToPlaylistListeningParties < ActiveRecord::Migration[8.2]
  def change
    add_column :playlist_listening_parties, :playing, :boolean, default: false, null: false
  end
end
