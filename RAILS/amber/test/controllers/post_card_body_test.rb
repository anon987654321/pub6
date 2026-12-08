# frozen_string_literal: true

require "test_helper"

# A post body is stored as HTML. The feed card printed it escaped, so the
# 2026-11-03 screenshot sweep showed a literal "<p>Regnjakke-uke..." in the
# feed; the card now renders it through rich_text, the same allowlist the
# show page uses. A short untitled body is the card's title instead, as plain
# text, and is not shown twice (shared/_post_card).
class PostCardBodyTest < ActionDispatch::IntegrationTest
  def test_a_short_untitled_body_is_the_title_as_plain_text
    post posts_url, params: { post: { body: "<p>Regnjakke-uke i <strong>Bergen</strong><script>alert(1)</script></p>",
                                      anonymous: true } }

    get posts_url

    assert_response :success
    refute_includes response.body, "&lt;p&gt;Regnjakke"
    assert_select ".post-reading-title", text: /Regnjakke-uke i Bergen/
    assert_select ".feed-card script", count: 0
  end

  def test_a_long_body_renders_its_markup_and_drops_what_the_allowlist_refuses
    words = "Regnjakke-uke i <strong>Bergen</strong>. " + ("Mer regn enn vanlig denne uka. " * 8)
    post posts_url, params: { post: { body: "<p>#{words}<script>alert(1)</script></p>", anonymous: true } }

    get posts_url

    assert_response :success
    assert_select ".feed-card-body p", text: /Regnjakke-uke i Bergen/
    assert_select ".feed-card-body strong", "Bergen"
    assert_select ".feed-card-body script", count: 0
  end
end
