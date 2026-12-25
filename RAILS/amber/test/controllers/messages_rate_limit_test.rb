# frozen_string_literal: true

require "test_helper"

# A message is a write another member sees, and one to the master bot is an
# outside-model call. A member can send thirty in five minutes, not unboundedly.
class MessagesRateLimitTest < ActionDispatch::IntegrationTest
  setup do
    @me = member("me")
    @friend = member("friend")
    Connection.create!(requester: @me, addressee: @friend, status: "accepted")
    post session_path, params: { email_address: @me.email_address, password: "password" }
  end

  def member(name)
    User.strict_loading(false).create!(
      email_address: "#{name}-#{SecureRandom.hex(4)}@example.test", password: "password",
      email_verified_at: Time.current
    )
  end

  def send_message(body) = post(messages_path, params: { message: { recipient_id: @friend.id, body: body } })

  test "the thirty-first message in five minutes is refused with the rate limit notice" do
    30.times { |i| send_message("hei #{i}") }
    assert_equal 30, Message.where(sender: @me).count

    send_message("én til")

    assert_redirected_to messages_path
    assert_equal I18n.t("shared.flash.rate_limited"), flash[:alert]
    assert_equal 30, Message.where(sender: @me).count
  end
end
