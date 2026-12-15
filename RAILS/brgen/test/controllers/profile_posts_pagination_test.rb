# frozen_string_literal: true

require "test_helper"

# A profile with more posts than a page keeps going: the first page ends in the
# infinite-scroll sentinel, with the pager for a reader without JavaScript,
# and both lead to the same second page.
class ProfilePostsPaginationTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    host! "brgen.no"
    handle = "mange_#{SecureRandom.hex(3)}"
    @author = User.create!(email_address: "#{handle}@brgen.no", password: "password123", username: handle)
  end

  def posts(count, **attrs)
    count.times.map { |i| Post.create!(user: @author, city: @city, title: "Innlegg #{i}", content: "hei", **attrs) }
  end

  test "a profile past one page ends in the sentinel and a no-JS pager" do
    posts(27)

    get user_path(@author)

    assert_select "ul#profile-posts > li", 25
    assert_select "#profile-posts-sentinel a[rel=next][href=?]", user_path(@author, page: 2)
    assert_select "noscript", 1
  end

  test "a profile that fits one page has no sentinel" do
    posts(3)

    get user_path(@author)

    assert_select "ul#profile-posts > li", 3
    assert_select "#profile-posts-sentinel", count: 0
  end

  test "page two goes on from page one, without anonymous posts" do
    shown = posts(26)
    posts(1, anonymous: true)

    get user_path(@author, page: 2)

    assert_select "ul#profile-posts > li", 1
    assert_select "ul#profile-posts", text: /#{shown.first.title}/
  end
end
