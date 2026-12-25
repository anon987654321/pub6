# frozen_string_literal: true

require "test_helper"

# The quick composer on the front page: its draft survives a close, it counts
# what is written beside the Live cap, and it asks before discarding work.
class FeedComposerMarkupTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    host! "brgen.no"
    get root_path
    assert_response :success
    @launcher = Nokogiri::HTML(response.body).at_css(".compose_launcher")
  end

  test "the draft is kept by the shared draft store" do
    form = @launcher.at_css("dialog form.composer_form")

    # A first-visit guest may not have a persisted identity. Never restore an
    # unscoped draft from a previous account in the same browser.
    if form["data-controller"].split.include?("draft-store")
      assert_match(/\Abrgen-feed-compose-\d+\z/, form["data-draft-store-key-value"])
    else
      assert_nil form["data-draft-store-key-value"]
    end
  end

  test "the launcher navigates to the full form without JavaScript" do
    assert_equal new_post_path, @launcher.at_css("form[method=get]")["action"]
    assert_equal "submit", @launcher.at_css("button.compose_trigger")["type"]
    assert_equal "feed-composer-title", @launcher.at_css("dialog")["aria-labelledby"]
    assert_equal I18n.t("feed.compose_local_prompt", city: "Bergen"), @launcher.at_css(".compose_trigger_prompt").text.strip
  end

test "the closed pill carries a camera that opens the composer" do
  camera = @launcher.at_css(".compose_launcher > button.compose_camera, button.compose_camera")

  refute_nil camera, "the closed pill has no camera"
  assert_equal "button", camera["type"]
  assert_equal "click->feed-compose#openWithCamera", camera["data-action"]
  assert_equal I18n.t("compose.add_photo"), camera["aria-label"]
  refute_nil camera.at_css("svg")
  assert_nil @launcher.at_css("form[method=get] button.compose_camera"), "a camera inside the get form would submit it"
end

test "the prompt fits the pill on one line at phone width" do
  prompt = I18n.t("feed.compose_local_prompt", city: "Bergen")

  assert_operator prompt.length, :<=, 24, "#{prompt.inspect} is cut by the ellipsis at 390px"
end

  test "the composer counts what is written beside the Live cap" do
    body = @launcher.at_css(".composer_body")

    assert_includes body["data-controller"].split, "character-counter"
    assert_equal "input", body.at_css("textarea")["data-character-counter-target"]
    refute_nil body.at_css("[data-character-counter-target=counter]")
    assert_includes body.text, I18n.t("feed.compose_live_limit", count: Post::LIVE_CONTENT_MAX)
  end

  test "closing asks first, by button, backdrop or Esc" do
    assert_equal I18n.t("feed.compose_discard"), @launcher["data-feed-compose-discard-value"]
    assert_includes @launcher.at_css("dialog")["data-action"], "cancel->feed-compose#cancel"
  end
end
