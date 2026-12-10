# frozen_string_literal: true

require "test_helper"

# shared/_post_vote_rail with no reader at all. Posting and chat need no
# account on brgen and amber, so a visitor sees the arrows like everyone else;
# a vote counts once per account, so either arrow opens the sign-in prompt.
class PostVoteRailTest < ActionView::TestCase
  teardown { Current.reset }

  test "a visitor's arrows open the sign-in prompt" do
    Current.user = nil
    post = Post.new(id: 41, title: "Stem")
    def post.score = 7

    render partial: "shared/post_vote_rail", locals: { post:, vote_path: "/posts/41/vote" }
    rail = Nokogiri::HTML5.fragment(rendered)
    arrows = rail.css(".post_vote_rail button.post_vote_button")
    prompt = rail.at_css("section.post_auth_prompt[popover]")

    assert_equal [ I18n.t("post.upvote"), I18n.t("post.downvote") ], arrows.map { |b| b["aria-label"] }
    refute_nil prompt, "the arrows open nothing"
    assert(arrows.all? { |b| b["popovertarget"] == prompt["id"] })
    assert_equal "7", rail.at_css(".post_vote_score").text.strip
    assert_includes prompt.at_css("h2").text, I18n.t("post.vote_prompt_title")
    assert_equal new_session_path, prompt.at_css("a.button_primary")["href"]
    assert_nil rail.at_css(".post_auth_prompt_trigger"), "the arrows are the trigger"
    assert(arrows.all? { |b| b.at_css("svg") }, "an arrow lost its icon")
  end

  test "with no vote path the score stays plain" do
    Current.user = nil
    post = Post.new(id: 42, title: "Stem")

    render partial: "shared/post_vote_rail", locals: { post:, vote_path: nil }

    assert_nil Nokogiri::HTML5.fragment(rendered).at_css("button.post_vote_button")
  end
end
