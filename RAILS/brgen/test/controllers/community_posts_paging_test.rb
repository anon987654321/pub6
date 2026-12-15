# frozen_string_literal: true

require "test_helper"

# A community's posts page the way every other feed does: the infinite-scroll
# sentinel that fetches the page's own next page, and the pager kept
# for a reader without JavaScript.
class CommunityPostsPagingTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.current_tenant = @city
    host! "brgen.no"
    @owner = User.strict_loading(false).create!(
      email_address: "cpp_#{SecureRandom.hex(3)}@brgen.no", password: "password123",
      username: "cpp_#{SecureRandom.hex(3)}", guest: false
    )
  end

  teardown do
    ActsAsTenant.current_tenant = nil
    Current.reset
  end

  def community(privacy: "public", posts: 0)
    club = Community.create!(name: "Lag #{SecureRandom.hex(3)}", user: @owner, privacy:)
    club.community_memberships.create!(user: @owner, role: "owner")
    posts.times do |n|
      Post.create!(user: @owner, city: @city, community: club, title: "Innlegg #{n}", content: "Tekst")
    end
    club
  end

  test "a community with a second page carries the sentinel and a no-JS pager" do
    club = community(posts: 26)

    get community_path(club)

    assert_response :success
    assert_select "ul#community-posts > li", 25
    assert_select "#community-posts-sentinel[data-infinite-scroll-list-value='community-posts'] a[rel=next][href=?]",
                  community_path(club, page: 2)
    assert_match %r{<noscript>.*page=2.*</noscript>}m, response.body
  end

  test "page two is the community's own posts, keeping the flair it was opened with" do
    club = community(posts: 3)
    club.update!(flairs: "Tur")
    26.times { |n| Post.create!(user: @owner, city: @city, community: club, title: "Tur #{n}", content: "Tekst", flair: "Tur") }

    get community_path(club, flair: "Tur")
    get css_select("#community-posts-sentinel a[rel=next]").first["href"]

    assert_select "ul#community-posts > li", 1
    assert_select "ul#community-posts", text: /Tur \d/
    assert_select ".infinite-scroll-end", 1
  end
end
