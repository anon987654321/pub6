# frozen_string_literal: true

class PostsController < ApplicationController
  before_action :require_real_user, except: %i[index show create]
  before_action :require_verified_email, only: :create
  before_action :set_post, only: %i[show destroy like]
  before_action :authorize_owner!, only: :destroy

  def index
    @pagy, @posts = pagy(Post.public_feed.with_photos_for_display.includes(:outfit, :item, user: %i[profile privacy_setting]))
  end

  def feed
    @pagy, @posts = pagy(Current.user.feed_posts.with_feed_comment_count.with_photos_for_display.includes(:outfit, :item, user: %i[profile privacy_setting]))
  end

  def show
    return head :not_found unless @post.accessible_by?(Current.user)

    if @post.ppv?
      response.headers["X-Robots-Tag"] = "noindex, nofollow, noarchive"
      response.headers["Cache-Control"] = "private, no-store"
    end
    @comments = @post.root_comments
    @comment = Comment.new
    # A Turbo prefetch on hover or a crawler is not a reader; bsdports skips
    # those the same way.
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

    @post = Current.user.posts.build(post_params)
    @post.anonymous = true if guest? || ActiveModel::Type::Boolean.new.cast(post_params[:anonymous])

    if @post.save
      Shared::MediaProcessingJob.perform_later("Post", @post.id, "photos", variants: Post::PHOTO_VARIANTS) if @post.photos.attached?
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
    return head :not_found unless @post.accessible_by?(Current.user)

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

  # posts#show reads user, outfit and item directly, and the Article schema
  # reads the author again. Bare `find` left all three to lazy loading, which
  # strict_loading refuses outright — the page only worked because production
  # does not enable it.
  def set_post = @post = Post.with_photos_for_display.includes(:outfit, :item, user: :privacy_setting).find(params[:id])
  def authorize_owner!
    redirect_to(posts_path, alert: t("shared.flash.not_authorized")) unless @post.user == Current.user
  end

  def post_params
# A guest posts anonymously and without photos: a stranger has no account
# to purge an upload from.
permitted = params.require(:post).permit(:body, :outfit_id, :item_id, :anonymous, photos: [])
permitted.delete(:photos) if guest?
    if permitted[:outfit_id].present? && Current.user.outfits.where(id: permitted[:outfit_id]).none?
      permitted[:outfit_id] = nil
    end
    if permitted[:item_id].present? && Current.user.items.where(id: permitted[:item_id]).none?
      permitted[:item_id] = nil
    end
    permitted
  end
end
