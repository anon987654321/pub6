# frozen_string_literal: true

class Playlist::TracksController < Playlist::BaseController
  before_action :require_real_user
  before_action :set_container
  before_action :authorize_editor!

  def create
    title = params.dig(:playlist_track, :title)
    artist = params.dig(:playlist_track, :artist)
    source_url = params.dig(:playlist_track, :source_url)
    # find_or_create_by on title/artist/url used to attach someone else's
    # private upload (and its audio_file) to this playlist. Reuse only a
    # row the editor is allowed to see; otherwise mint one they own.
    track = Playlist::Track.find_by(title:, artist:, source_url:)
    track = nil unless track && track_visible_to?(track)
    track ||= Playlist::Track.new(track_params.merge(user: Current.user, title:, artist:, source_url:))
    if track.new_record? && !track.save
      return redirect_to target_path(@set || @playlist), alert: track.errors.full_messages.to_sentence
    end

    if @set
      @set.add_track!(track, user: Current.user)
      redirect_to set_path(@set), notice: t("flash.playlist.track_added")
    else
      @playlist.add_track!(track, user: Current.user)
      redirect_to playlist_path(@playlist), notice: t("flash.playlist.track_added")
    end
  end

  def destroy
    if @set
      @set.set_tracks.find(params[:id]).destroy
      redirect_to set_path(@set)
      return
    end

    @playlist.playlist_tracks.find(params[:id]).destroy
    redirect_to playlist_path(@playlist)
  end

  def update
    rows = @set ? @set.set_tracks : @playlist.playlist_tracks
    reorder(rows, rows.find(params[:id]), params[:position].to_i)
    head :ok
  end

  private

  # The drag says where one row landed. Writing that number to it alone left two
  # rows on the same place, so every row is numbered again around it.
  def reorder(rows, join, position)
    rows.transaction do
      ids = rows.reorder(:position, :id).pluck(:id) - [ join.id ]
      ids.insert((position - 1).clamp(0, ids.size), join.id)
      ids.each.with_index(1) { |id, place| rows.unscope(:order).where(id:).update_all(position: place) }
    end
  end

  def set_container
    if params[:set_id]
      @set = Playlist::Set.find(params[:set_id])
    elsif params[:playlist_id]
      @playlist = find_by_slug_or_id(::Playlist::Playlist, params[:playlist_id])
    else
      redirect_to playlists_path
    end
  end

  def track_params
    params.require(:playlist_track).permit(:title, :artist, :album, :duration_seconds, :source_type, :source_url, :genre, :privacy, :expires_at)
  end

  # user_id, not user: @set and @playlist both come from finders with nothing
  # preloaded, and strict_loading_by_default raises on the association read
  # before the comparison — so the owner's own edit failed here too. The
  # collaboration lookup below is a query rather than a lazy read, so it was
  # never the part that broke.
  def authorize_editor!
    target = @set || @playlist
    return if Current.user && target&.user_id == Current.user.id

    collab = target&.collaborations&.find_by(user: Current.user)
    return if collab && %w[owner editor].include?(collab.role)

    target_path = target ? target_path(target) : playlists_path
    redirect_to target_path, alert: t("shared.flash.not_authorized")
  end

  def target_path(target)
    target.is_a?(Playlist::Set) ? set_path(target) : playlist_path(target)
  end

  def track_visible_to?(track)
    track.visible_to?(Current.user)
  end
end
