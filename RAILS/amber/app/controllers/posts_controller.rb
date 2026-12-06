# frozen_string_literal: true

class PostsController < ApplicationController
  before_action :require_real_user, except: %i[index show create]
  before_action :require_verified_email, only: :create
  before_action :set_post, only: %i[show destroy like]
  before_action :authorize_owner!, only: :destroy

  def index
    @pagy, @posts = pagy(Post.public_feed.includes(:outfit, :item, user: :profile))
  end

  def feed
    @pagy, @posts = pagy(Current.user.feed_posts.with_feed_comment_count.includes(:outfit, :item, user: :profile))
  end

  def show
    @comments = @post.root_comments
    @comment = Comment.new
    # A Turbo prefetch or a crawler is not a reader.
    @post.record_activity!("AmberPostViewed", source_vertical: "amber") unless passive_request?
  end

  def new
    @post = Post.new
  end

  def create
    anon = Shared::AnonymousPost.new(request: request, user: Current.user)
    unless anon.allowed?
      redirect_to new_registration_path,
        alert: t("flash.anonymous_post_limit", limit: Shared::AnonymousPost::LIMIT)
      return
    end

    permitted = post_params
    @post = Current.user.posts.build(permitted)
    @post.anonymous = true if guest? || ActiveModel::Type::Boolean.new.cast(permitted[:anonymous])

    if @post.save
      anon.record_post!
      @post.record_activity!("AmberPostCreated", source_vertical: "amber") unless guest?
      redirect_to(guest? ? root_path : posts_path,
                  notice: t(guest? ? "flash.posted_anonymously" : "flash.posted"))
    else
      render :new, status: :unprocessable_content
    end
  end

  def destroy
    @post.record_activity!("AmberPostRemoved", source_vertical: "amber")
    @post.destroy!
    redirect_to posts_path, notice: t("flash.post_deleted")
  end

  def like
    liked = @post.like!(Current.user)
    @post.broadcast_live_counts if liked
    @post.record_activity!("AmberPostLiked", source_vertical: "amber")
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace(helpers.dom_id(@post, :like), partial: "posts/like_button", locals: { post: @post })
      end
      format.html { redirect_back fallback_location: posts_path }
    end
  end

  private

  # The page and the Article schema both read the author, and strict_loading
  # refuses the lazy load, so all three associations are preloaded here.
  def set_post = @post = Post.includes(:user, :outfit, :item).find(params[:id])

  def authorize_owner!
    redirect_to(posts_path, alert: t("shared.flash.not_authorized")) unless @post.user == Current.user
  end

  def post_params
    permitted = params.require(:post).permit(:body, :outfit_id, :item_id, :anonymous)
    permitted[:outfit_id] = owned_id(Current.user.outfits, permitted[:outfit_id])
    permitted[:item_id] = owned_id(Current.user.items, permitted[:item_id])
    permitted
  end

  # A post may reference only an outfit or garment its author owns.
  def owned_id(scope, id)
    return nil if id.blank?

    scope.exists?(id: id) ? id : nil
  end
end
