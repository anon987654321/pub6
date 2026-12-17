# frozen_string_literal: true

require "test_helper"

# A post body is stored as HTML. The feed card printed it escaped, so the
# 2026-11-03 screenshot sweep showed a literal "<p>Regnjakke-uke..." in the
# feed; the card now renders it through rich_text, the same allowlist the
# show page uses. A post has no title, so its words are said once
# and the time links to it (shared/_post_card, title: false).
class PostCardBodyTest < ActionDispatch::IntegrationTest
  def test_paid_content_is_not_disclosed_on_public_pages
    owner = User.strict_loading(false).create!(email_address: "paid-post@example.test", password: "password")
    locked = owner.posts.create!(body: "Private paid outfit secret", price_minor: 100)
    [ root_url, posts_url ].each do |path|
      get path
      assert_response :success
      refute_includes response.body, locked.body
    end
    get post_url(locked)
    assert_response :not_found
    refute_includes response.body, locked.body
  end

  def test_unentitled_member_cannot_interact_with_paid_post
    owner = User.strict_loading(false).create!(email_address: "paid-owner@example.test", password: "password")
    locked = owner.posts.create!(body: "Paid note", price_minor: 100)
    member = User.strict_loading(false).create!(email_address: "paid-reader@example.test", password: "password")
    post session_path, params: { email_address: member.email_address, password: "password" }
    post post_vote_path(locked), params: { vote: { value: 1 } }
    assert_response :not_found
    assert_equal 0, locked.votes.count
  end

  def test_a_short_body_is_shown_once_without_a_title
    post posts_url, params: { post: { body: "<p>Regnjakke-uke i <strong>Bergen</strong><script>alert(1)</script></p>",
                                      anonymous: true } }

    get posts_url

    assert_response :success
    refute_includes response.body, "&lt;p&gt;Regnjakke"
    assert_select ".post_reading_title", count: 0
    assert_select ".feed_card_body", text: /Regnjakke-uke i Bergen/
    assert_select ".feed_card_byline a time"
    assert_select ".feed_card script", count: 0
  end

  def test_a_long_body_renders_its_markup_and_drops_what_the_allowlist_refuses
    words = "Regnjakke-uke i <strong>Bergen</strong>. " + ("Mer regn enn vanlig denne uka. " * 8)
    post posts_url, params: { post: { body: "<p>#{words}<script>alert(1)</script></p>", anonymous: true } }

    get posts_url

    assert_response :success
    assert_select ".feed_card_body p", text: /Regnjakke-uke i Bergen/
    assert_select ".feed_card_body strong", "Bergen"
    assert_select ".feed_card_body script", count: 0
  end
end
