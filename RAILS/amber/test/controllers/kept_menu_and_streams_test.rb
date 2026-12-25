# frozen_string_literal: true

require "test_helper"

# What Turbo keeps or pushes between pages belongs to one reader.
class KeptMenuAndStreamsTest < ActionDispatch::IntegrationTest
  include ActionCable::TestHelper

  test "the tab bar is a new one after signing in and after choosing a language" do
    get posts_path
    guest = kept_bar
    sign_in member("inn")
    get posts_path
    signed_in = kept_bar
    get posts_path(locale: :en)

    assert_equal 3, [ guest, signed_in, kept_bar ].uniq.size
    assert_select "##{kept_bar} nav#app-tab-bar a.amber_camera_button[href=?]", new_item_path
  end

  test "saving an outfit refreshes its owner's page only" do
    owner = member("eier")
    other = member("annen")

    assert_broadcasts("amber:outfits:#{other.id}", 0) do
      perform_enqueued_jobs { Outfit.create!(user: owner, name: "Mandag") }
    end
    sign_in other
    get outfits_path
    signed = Turbo::StreamsChannel.signed_stream_name("amber:outfits:#{other.id}")
    assert_select "turbo-cable-stream-source[signed-stream-name=?]", signed
  end

  test "the chat widget answers in its own form" do
    sign_in member("skriver")
    get messages_widget_path
    assert_select "form#widget-message-form"

    post messages_path, params: { origin: "widget", message: { body: "Hei", recipient_id: 0 } }, as: :turbo_stream
    assert_response :unprocessable_entity
    assert_select "turbo-stream[action=replace][target=widget-message-form]"
  end

  private

  def kept_bar = css_select("[data-turbo-permanent]:has(#app-tab-bar)").first["id"]

  def member(name)
    User.strict_loading(false).create!(email_address: "#{name}-#{SecureRandom.hex(3)}@example.no", password: "password123",
                                       email_verified_at: Time.current)
  end

  def sign_in(user)
    post session_path, params: { email_address: user.email_address, password: "password123" }
  end
end
