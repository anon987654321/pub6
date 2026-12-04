# frozen_string_literal: true

class PostsInfiniteScrollReflex < Shared::InfiniteScrollReflex
  renders "posts/post", as: :post, wrap_in: :li

  def append_selector = "#posts-feed"
  def position = "beforeend"

  private

  def scope
    scope = Post.sorted_lane(element.dataset["sort"], viewer: Current.user)
    scope = Post.visible_to(Current.user).merge(scope)
    scope = Brgen::HomeFeed.exclude_blocked(scope, Current.user)
    scope = scope.includes(:user, :community, :viewer_vote)
    # The card partial reads image and images per line; the index scope carries
    # both preloads, and an appended page pays them per post instead.
    scope = scope.with_attached_image.with_attached_images
    Shared::LiveSearch.call(scope, query: element.dataset["q"], columns: %w[title content])
  end
end
