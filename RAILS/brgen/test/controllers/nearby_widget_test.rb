# frozen_string_literal: true

require "test_helper"

# Ambient chat widget: without GPS → #brgen lobby inline; with GPS → geo room.
# Soft guests chat without signup (Craigslist-style).
class NearbyWidgetTest < ActionDispatch::IntegrationTest
  FIXTURE_PASSWORD = "password123"

  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    host! "brgen.no"
  end

  teardown { ActsAsTenant.current_tenant = nil }

  test "without coordinates the widget opens #brgen lobby with a composer" do
    get_widget

    assert_response :success
    assert_includes response.body, "#brgen"
    assert_select "form#nearby_widget_message"
    assert_select "form textarea, form input[type=text]"
    assert_match(/nearby-chat#locate/, response.body)
    assert_select "input[name=origin][value=widget]"
    refute_match(/>\s*(Loading the room|Laster rommet)…?\s*</, response.body)
  end

  test "the widget is reachable without signing in" do
    get_widget

    assert_response :success
    assert_select "turbo-frame#nearby-chat-widget-frame"
    refute_match(/Sign in to message|Sign in to join/i, response.body)
  end

  test "soft guest can send a message through the widget" do
    get_widget
    assert_response :success

    conversation = Conversation.find_by(slug: "brgen")
    assert conversation, "lobby channel should exist after widget open"

    assert_difference -> { Message.count }, +1 do
      post conversation_messages_path(conversation),
           params: {
             message: { content: "hei fra hjørnet", message_type: "text" },
             origin: "widget",
           },
           as: :turbo_stream
    end
    assert_response :success
    assert_match(/nearby_widget_message|nearby-chat-widget-composer/, response.body)
  end

  # The composer that comes back after a send has to be usable for the *next*
  # send: the reset form must be an empty create form, not a PATCH of the
  # message just persisted, for which no route exists. A content assertion alone
  # passes while the second send is impossible, so this one checks its shape.
  test "the composer returned after a send is an empty create form" do
    get_widget
    conversation = Conversation.find_by(slug: "brgen")

    post conversation_messages_path(conversation),
         params: { message: { content: "første melding", message_type: "text" }, origin: "widget" },
         as: :turbo_stream

    assert_response :success
    assert_select "form#nearby_widget_message" do
      assert_select "input[name=_method]", 0, "reset composer must not be a PATCH form"
      assert_select "textarea" do |fields|
        assert_equal "", fields.first.text.strip, "reset composer must not keep the sent text"
      end
    end
    assert_includes response.body, conversation_messages_path(conversation)
  end

  test "a soft guest can send twice in a row" do
    get_widget
    conversation = Conversation.find_by(slug: "brgen")

    assert_difference -> { Message.count }, +2 do
      [ "en", "to" ].each do |body|
        post conversation_messages_path(conversation),
             params: { message: { content: body, message_type: "text" }, origin: "widget" },
             as: :turbo_stream
        assert_response :success
      end
    end

    assert_equal [ "en", "to" ], conversation.messages.order(:created_at).last(2).map(&:content)
  end

  test "a validation miss keeps the rejected text so it is not lost" do
    get_widget
    conversation = Conversation.find_by(slug: "brgen")

    assert_no_difference -> { Message.count } do
      post conversation_messages_path(conversation),
           params: { message: { content: "", message_type: "text" }, origin: "widget" },
           as: :turbo_stream
    end

    assert_response :unprocessable_entity
    assert_select "form#nearby_widget_message"
    assert_select "input[name=_method]", 0
  end

  test "the widget renders without the application layout" do
    get_widget

    assert_response :success
    # A turbo-frame body, not a page: inside the layout this answered 64,640
    # bytes and carried a second copy of the widget that requested it.
    refute_match(/<!DOCTYPE html>/i, response.body)
    refute_match(/nearby-chat-widget-tab/, response.body)
    assert_select "turbo-frame#nearby-chat-widget-frame"
  end

  test "with coordinates the widget renders the nearby room" do
    sign_in_as(located_user)

    get_widget

    assert_response :success
    assert_includes response.body, "#nearby"
    assert_select "[data-nearby-chat-target=?]", "log"
    assert_select "form textarea, form input[type=text]"
  end

  # The tab and the frame's room line both read
  # Shared::UiHelper#ambient_chat_room_label, so the tab ships the room it will
  # land in and nothing relabels it after load.
  test "the chat tab renders the room name server-side, so nothing relabels after load" do
    get root_path

    assert_response :success
    assert_select "[data-nearby-chat-target=?]", "tabLabel" do |labels|
      assert_equal 1, labels.size
      assert_equal "brgen", labels.first.text.strip,
                   "the tab must ship the room it will land in, not a placeholder the JS replaces"
    end
  end

  # The Messenger handoff sits in the widget's header, which the layout renders;
  # the turbo-frame response carries only the room.
  test "the widget header links to Messenger" do
    get root_path

    assert_response :success
    assert_select ".nearby-chat-widget-header a.nearby-chat-widget-messenger",
                  text: I18n.t("chat.open_messenger"), count: 1
  end

  test "the tab label and the frame's room line come from the same source" do
    sign_in_as(located_user)

    get root_path
    assert_response :success
    tab_label = css_select("[data-nearby-chat-target=tabLabel]").first.text.strip

    get_widget
    assert_response :success
    frame_room = css_select("[data-nearby-chat-target=mode] strong").first.text.strip

    assert_equal "nearby", tab_label
    assert_equal "##{tab_label}", frame_room,
                 "syncLabelsFromFrame strips the leading # and assigns; if these disagree the tab relabels on load"
  end

  private

  def located_user
    User.strict_loading(false).create!(
      email_address: "widget-#{SecureRandom.hex(4)}@brgen.no",
      password: FIXTURE_PASSWORD, city: @city,
      latitude: 60.39, longitude: 5.32
    )
  end

  def sign_in_as(user)
    post session_path, params: { email_address: user.email_address, password: FIXTURE_PASSWORD }
  end

  # Frame request — same path the dock uses; avoids the layout's lazy
  # "Loading…" placeholder matching lobby assertions.
  def get_widget
    get nearby_widget_path, headers: { "Turbo-Frame" => "nearby-chat-widget-frame" }
  end
end
