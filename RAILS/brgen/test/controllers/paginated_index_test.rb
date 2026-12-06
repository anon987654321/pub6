# frozen_string_literal: true

require "test_helper"

# The index actions that paginate, and the pager they all render.
#
# What these assert is the property the change was for: the page renders a
# bounded number of rows. Not the pagy call, which is an implementation detail
# — a later move to a different paginator should keep these green.
class PaginatedIndexTest < ActionDispatch::IntegrationTest
  TEST_PASSWORD = ENV.fetch("BRGEN_TEST_PASSWORD") { SecureRandom.hex(16) }

  # A page of rows beyond one screenful, so an unpaginated action is visibly
  # different from a paginated one.
  OVERFLOW = 30

  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    host! "brgen.no"
  end

  teardown { ActsAsTenant.current_tenant = nil }

  def user(prefix)
    User.strict_loading(false).create!(
      email_address: "#{prefix}-#{SecureRandom.hex(4)}@brgen.no",
      password: TEST_PASSWORD, city: @city,
    )
  end

  def sign_in(user)
    post session_path, params: { email_address: user.email_address, password: TEST_PASSWORD }
  end

  # A signed-in reader holding more saved posts than one page shows.
  def reader_with_saved_posts(prefix)
    reader = user("#{prefix}-reader")
    author = user("#{prefix}-author")
    community = Community.create!(name: "Cm #{SecureRandom.hex(3)}", slug: "cm-#{SecureRandom.hex(4)}")

    OVERFLOW.times do |i|
      saved_post = Post.create!(user: author, community:, title: "#{prefix} post #{i}", content: "…")
      Bookmark.create!(user: reader, post: saved_post)
    end

    sign_in(reader)
  end

  test "bookmarks index paginates rather than rendering every bookmark" do
    ActsAsTenant.with_tenant(@city) do
      reader_with_saved_posts("bm")
      get saved_path

      assert_response :success

      # Counted in the response, not through assigns — that needs the
      # rails-controller-testing gem, and the rendered row count is the thing
      # that actually costs memory on a 1GB box.
      rendered = css_select(".post-feed > *").size
      assert_operator rendered, :>, 0, "the page rendered no posts at all"
      assert_operator rendered, :<, OVERFLOW,
                      "bookmarks#index rendered all #{OVERFLOW} bookmarks; this list only grows"
      assert_select "nav.pager", 1, "a truncated list must say there is more"
    end
  end

  test "the shared pager offers a next page and no dead previous link on page one" do
    ActsAsTenant.with_tenant(@city) do
      reader_with_saved_posts("pg")
      get saved_path

      assert_response :success
      assert_select "nav.pager" do
        # page 1: a next link, and nothing pointing back past the first page.
        assert_select "a[rel=next]", 1
        assert_select "a[rel=prev]", 0, "page one must not offer a previous page"
      end
    end
  end

  # The pager is the one piece shared across three apps on two pagy majors. It
  # uses page/pages/next only; `prev` is `previous` in pagy 43 and would raise.
  test "the pager renders on a pagy 43 app without calling a pagy 9 helper" do
    ActsAsTenant.with_tenant(@city) do
      reader_with_saved_posts("mj")

      # pagy_nav does not exist on 43; if the pager ever reaches for it this
      # raises NoMethodError rather than rendering, which is the bug that shipped
      # in hashtags/show and went unnoticed because it needs a second page.
      assert_nothing_raised { get saved_path }
      assert_response :success
    end
  end

  test "a saved list with nothing to paginate renders no pager" do
    ActsAsTenant.with_tenant(@city) do
      sign_in(user("single"))
      get saved_path

      assert_response :success
      assert_select "nav.pager", 0, "one page of results needs no pagination chrome"
    end
  end
end
