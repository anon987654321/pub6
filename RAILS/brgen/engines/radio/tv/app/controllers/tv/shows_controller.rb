# frozen_string_literal: true

module Tv
  class ShowsController < BaseController
    def index
      @channel = Tv::Channel.publicly_visible.find_by!(slug: params[:channel_slug])
      @pagy, @shows = pagy(@channel.shows.published)
      # One grouped count for the page. The card asked each show for
      # episodes.count, so a page of twenty cards was twenty COUNTs.
      @episode_counts = Tv::Episode.where(show_id: @shows.map(&:id)).group(:show_id).count
    end

    def show
      @channel = Tv::Channel.publicly_visible.find_by!(slug: params[:channel_slug])
      @show = @channel.shows.published.find_by!(slug: params[:slug])
      @episodes = @show.episodes.listed
      @show.record_activity!("TvShowViewed", source_vertical: "tv", locality: @channel&.slug) # wired via shared concern
    end
  end
end
