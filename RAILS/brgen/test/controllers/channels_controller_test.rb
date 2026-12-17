# frozen_string_literal: true

require "test_helper"

class ChannelsControllerTest < ActionDispatch::IntegrationTest
  setup do
    host! "brgen.no"
    # Channel bots are city-less; keep tenant off for seating.
    ActsAsTenant.current_tenant = nil if defined?(ActsAsTenant)
  end

  test "index lists public channel rooms" do
    get channels_path
    assert_response :success
    assert_includes response.body, "channels_index"
    assert_includes response.body, "#brgen"
    assert_includes response.body, "#markedsplass"
    assert_includes response.body, channel_path("dating")
  end

  test "show seeds channel and renders room" do
    assert_difference -> { Conversation.where(slug: "brgen").count }, 1 do
      get channel_path("brgen")
    end
    assert_response :success
    assert_includes response.body, "channel_room"
    assert_includes response.body, "#brgen"
    assert_includes response.body, "channel_log"

    channel = Conversation.find_by!(slug: "brgen")
    assert channel.channel?
    assert channel.messages.exists?, "welcome line from host bot"
  end

  # A reply link led a visitor with no session to a 404, and in a room where
  # people go by handle the page gave away who they were: by id, by username in
  # the private-message button, and by name in a quoted reply.
  test "a member's line names them by handle and nothing else" do
    author = create_member("ola_nordmann_#{SecureRandom.hex(3)}")
    get channel_path("brgen")
    room = Conversation.find_by!(slug: "brgen")
    room.join!(author)
    line = room.messages.create!(sender: author, message_type: "text", content: "Noen ved Bryggen?")
    room.messages.create!(sender: author, message_type: "text", content: "Hallo?", parent_id: line.id)

    sign_in_member(create_member("leser_#{SecureRandom.hex(3)}"))
    get channel_path("brgen", reply_to: line.id)

    assert_response :success
    refute_includes response.body, author.username
    refute_includes response.body, %(data-sender-id="#{author.id}")
    assert_select "#message_#{line.id} .msg_actions a[data-action=?]", "message-reply#start"
    assert_select "#new_message input[name='message[parent_id]'][value='#{line.id}']"
    assert_select "#message_#{line.id} article[data-from=peer]"
  end

  # The thread page lists its members by name, and it opened for a channel too.
  test "a channel opened as a conversation goes to the channel" do
    reader = create_member("leser_#{SecureRandom.hex(3)}")
    sign_in_member(reader)
    get channel_path("brgen")
    room = Conversation.find_by!(slug: "brgen")

    get conversation_path(room, reply_to: 5)
    assert_redirected_to channel_path("brgen", reply_to: 5)
  end

  test "show unknown slug redirects" do
    get channel_path("no-such-room")
    assert_redirected_to channels_path
  end

  test "show is idempotent" do
    get channel_path("maps")
    assert_response :success
    id = Conversation.find_by!(slug: "maps").id
    get channel_path("maps")
    assert_response :success
    assert_equal id, Conversation.find_by!(slug: "maps").id
  end

  # Channel names are IRC-style ("#brgen"): the rail once printed "#" on every
  # chip. Each chip shows the letter after the hash and names the room in full.
  test "the messenger rail shows each room's letter and names it in full" do
    host! "messenger.brgen.no"
    get "/"

    assert_response :success
    rooms = css_select(".messenger_rail_room")
    assert_equal Conversation::CHANNELS.size, rooms.size
    rooms.each do |room|
      assert_match(/\A[[:upper:]]\z/, room.at_css(".messenger_rail_hash").text.strip, room["aria-label"])
      assert room["aria-label"].start_with?("#"), room["aria-label"]
    end
  end

  # Every other test in this file runs tenant-less, so the channel is created
  # with city_id = nil and `belongs_to :city` answers nil without a query --
  # which is exactly the one case strict_loading cannot fire on. In production
  # every channel is city-scoped, so the room 500'd on every open.
  class CityScopedChannelTest < ActionDispatch::IntegrationTest
    setup do
      Brgen::CitySeed.sync! if City.table_exists?
      @city = City.find_by!(domain: "brgen.no")
      host! "brgen.no"
    end

    teardown { ActsAsTenant.current_tenant = nil }

    test "a city-scoped room renders its title and log" do
      get channel_path("brgen")

      assert_response :success
      assert_includes response.body, "channel_room"
      assert_includes response.body, "#brgen · #{@city.name}"
      assert_includes response.body, "channel_log"

      channel = Conversation.find_by!(slug: "brgen", city_id: @city.id)
      assert channel.messages.exists?, "welcome line from host bot"
    end

    test "a city-scoped room renders messages from a soft guest" do
      get channel_path("brgen")
      assert_response :success
      conversation = Conversation.find_by!(slug: "brgen", city_id: @city.id)

      post conversation_messages_path(conversation),
           params: { message: { content: "hei fra byen", message_type: "text" } }

      get channel_path("brgen")
      assert_response :success
      assert_includes response.body, "hei fra byen"
    end

    test "the channel list pluralises its message count" do
      get channel_path("brgen")
      conversation = Conversation.find_by!(slug: "brgen", city_id: @city.id)
      post conversation_messages_path(conversation), params: { message: { content: "hei", message_type: "text" } }
      count = conversation.messages.count
      # Out of the active window, so the card shows its message total.
      Message.where(conversation_id: conversation.id).update_all(created_at: 1.day.ago)

      get channels_path
      assert_operator count, :>, 1
      assert_includes response.body, I18n.t("channels.messages_count", count:)
    end

    test "a seated reader gets exactly one composer" do
      get channel_path("brgen")
      get channel_path("brgen")

      assert_response :success
      assert_equal 1, response.body.scan('id="new_message"').size
    end
  end

  private

  def create_member(name)
    User.strict_loading(false).create!(email_address: "#{name}@brgen.no", password: "password123", username: name, guest: false)
  end

  def sign_in_member(user)
    post session_path, params: { email_address: user.email_address, password: "password123" }
  end
end
