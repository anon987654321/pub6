# frozen_string_literal: true

class HashtagsController < ApplicationController
  allow_unauthenticated_access only: :show

  def show
    # The model normalizes the name it is asked for as it does the one it stores.
    @hashtag = Hashtag.find_by(name: params[:name].to_s)
    raise ActiveRecord::RecordNotFound unless @hashtag

    scope = Post.kept.visible_to(Current.user)
                .where(id: Tagging.where(hashtag_id: @hashtag.id, taggable_type: "Post").select(:taggable_id))
                .hot
                .with_attached_image
                .includes(:user, :community, :viewer_vote)
    @pagy, @posts = pagy(scope)
    @city_communities = Community.popular_cached(limit: 6)
  end
end
