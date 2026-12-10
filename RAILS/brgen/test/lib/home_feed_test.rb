# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

class Brgen::HomeFeedTest < ActiveSupport::TestCase
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.current_tenant = @city
    @reader = make_user("cold_reader")
    @followed = make_user("cold_followed")
    @other = make_user("cold_other")
  end

  teardown do
    ActsAsTenant.current_tenant = nil
  end

  test "following? detects following feed param" do
    assert Brgen::HomeFeed.following?(feed: "following")
    assert_not Brgen::HomeFeed.following?(feed: nil)
    assert_not Brgen::HomeFeed.following?(feed: "for_you")
  end

  test "an empty Following graph gets followed posts plus city popular posts" do
    mine = create_post(@reader, "Own post")
    local = create_post(@other, "Popular city post")
    local.update_column(:score, 20)

    assert Brgen::HomeFeed.following_cold_start?(feed: "following", authenticated: true, user: @reader)
    feed = Brgen::HomeFeed.scope(feed: "following", authenticated: true, user: @reader).to_a

    assert_includes feed.map(&:id), mine.id
    assert_includes feed.map(&:id), local.id
    assert_equal local.id, feed.first.id, "existing decayed-hot ranking puts the more-engaged city post first"
    assert feed.all? { |post| post.city_id == @city.id }
  end

  test "a reader with follows keeps the normal Following-only timeline" do
    followed_post = create_post(@followed, "Followed post")
    other_post = create_post(@other, "Unfollowed post")
    @reader.follow!(@followed)

    refute Brgen::HomeFeed.following_cold_start?(feed: "following", authenticated: true, user: @reader)
    feed = Brgen::HomeFeed.scope(feed: "following", authenticated: true, user: @reader)

    assert_includes feed.map(&:id), followed_post.id
    refute_includes feed.map(&:id), other_post.id
  end

  test "the fallback is restricted to the authenticated Following lane" do
    assert_not Brgen::HomeFeed.following_cold_start?(feed: "following", authenticated: false, user: @reader)
    assert_not Brgen::HomeFeed.following_cold_start?(feed: nil, authenticated: true, user: @reader)
    assert_not Brgen::HomeFeed.following_cold_start?(feed: "communities", authenticated: true, user: @reader)
  end

  test "the cold-start feed excludes blocked authors and removed posts" do
    blocked = create_post(@other, "Blocked post")
    removed = create_post(@followed, "Removed post")
    visible = create_post(@reader, "Visible post")
    @reader.block!(@other)
    removed.update_column(:removed_at, Time.current)

    ids = Brgen::HomeFeed.scope(feed: "following", authenticated: true, user: @reader).pluck(:id)

    assert_includes ids, visible.id
    refute_includes ids, blocked.id
    refute_includes ids, removed.id
  end

  test "cold-start popularity cannot cross city or private community boundaries" do
    club = Community.create!(name: "Private #{SecureRandom.hex(3)}", user: @other, privacy: "private", city: @city)
    hidden = Post.create!(user: @other, title: "Members only", content: "Private post", city: @city, community: club)
    local = create_post(@followed, "Local public post")
    oslo = City.find_by!(domain: "oshlo.no")
    remote = ActsAsTenant.with_tenant(oslo) do
      author = User.create!(email_address: "oslo-#{SecureRandom.hex(4)}@example.com",
                            password: "password12345", username: "oslo_#{SecureRandom.hex(3)}", city: oslo)
      Post.create!(user: author, title: "Oslo public post", content: "Another city", city: oslo)
    end

    ids = Brgen::HomeFeed.scope(feed: "following", authenticated: true, user: @reader).pluck(:id)

    assert_includes ids, local.id
    refute_includes ids, hidden.id
    refute_includes ids, remote.id
  end

  test "infinite scroll preserves the first page's author blocks" do
    blocked = create_post(@other, "Blocked post")
    visible = create_post(@followed, "Visible post")
    @reader.block!(@other)

    Current.set(user: @reader) do
      reflex = PostsInfiniteScrollReflex.allocate
      reflex.define_singleton_method(:element) { Struct.new(:dataset).new({ "sort" => "fresh" }) }
      ids = reflex.send(:scope).pluck(:id)

      assert_includes ids, visible.id
      refute_includes ids, blocked.id
    end
  end

  test "home and posts pagination use the same search relation as page one" do
    create_post(@followed, "Bergen sykkel marked")
    create_post(@other, "Bergen marked")
    query = "Bergen marked"

    Current.set(user: @reader) do
      home = Brgen::HomeFeed.scope(authenticated: true, user: @reader, sort: "latest")
      posts = Post.visible_to(@reader).merge(Post.sorted_lane("fresh", viewer: @reader))
      posts = Brgen::HomeFeed.exclude_blocked(posts, @reader)

      [ [ HomeInfiniteScrollReflex, home, "latest" ],
       [ PostsInfiniteScrollReflex, posts, "fresh" ] ].each do |klass, scope, sort|
        expected = Shared::LiveSearch.call(scope, query:, columns: %w[title content]).pluck(:id)
        reflex = klass.allocate
        reflex.define_singleton_method(:element) { Struct.new(:dataset).new({ "q" => query, "sort" => sort }) }

        assert_equal expected, reflex.send(:scope).pluck(:id), klass.name
      end
    end
  end

  test "feed rows append inside their list and keep the sentinel separate" do
    [ [ HomeInfiniteScrollReflex, "home-feed", "home-feed-sentinel" ],
     [ PostsInfiniteScrollReflex, "posts-feed", "posts-sentinel" ] ].each do |klass, list, sentinel|
      reflex = klass.allocate
      reflex.define_singleton_method(:element) { Struct.new(:id).new(sentinel) }

      assert_equal "##{list}", reflex.append_selector
      assert_equal "beforeend", reflex.position
      assert_equal "##{sentinel}", reflex.selector
      assert_equal :li, klass.row_wrapper
    end
  end

  test "radio interleaving survives the page boundary" do
    reflex = HomeInfiniteScrollReflex.allocate
    reflex.define_singleton_method(:element) { Struct.new(:dataset).new({}) }
    reflex.define_singleton_method(:render) { |partial:, locals:| [ partial, locals ] }
    record = Object.new
    reflex.instance_variable_set(:@records, [ record ])
    reflex.instance_variable_set(:@pagy, Struct.new(:next).new(3))
    track = Object.new

    Brgen::HomeFeed.stub(:radio_track_for, track) do
      assert_equal [ "home/radio_unit", { track:, position: 35 } ], reflex.send(:after_row, record, 35)
    end
    reflex.instance_variable_set(:@pagy, Struct.new(:next).new(nil))
    assert_nil reflex.send(:after_row, record, 35)
  end

  private

  def make_user(name)
    User.create!(
      email_address: "#{name}-#{SecureRandom.hex(4)}@brgen.no",
      password: "password12345",
      username: "#{name}_#{SecureRandom.hex(3)}",
      guest: false,
      city: @city
    )
  end

  def create_post(author, title)
    Post.create!(user: author, title:, content: "A local post", city: @city)
  end
end
