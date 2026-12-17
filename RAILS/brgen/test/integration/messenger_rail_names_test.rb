# frozen_string_literal: true

require "test_helper"

# The rooms were seven single letters beside the inbox, and seven full-width
# rows of one letter on a phone. Each is its name now, at every width.
class MessengerRailNamesTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    host! "messenger.brgen.no"
  end

  test "every room in the rail carries its name as visible text" do
    get "/"

    assert_response :success
    Conversation::CHANNELS.each_key do |slug|
      assert_select "nav.messenger_rail a.messenger_rail_room", text: I18n.t("channels.name.#{slug}", locale: :nb)
    end
    assert_select "nav.messenger_rail .visually_hidden", text: "#brgen", count: 0
  end
end
