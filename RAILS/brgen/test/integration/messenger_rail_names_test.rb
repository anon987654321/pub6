# frozen_string_literal: true

require "test_helper"

# On a phone the rooms rail is the room list. Each row printed one letter and
# kept the room's name visually hidden, so seven full-width rows read B, M, D,
# P, T, T, M. The name is real text now; only the wide 56px rail hides it.
class MessengerRailNamesTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    host! "messenger.brgen.no"
  end

  test "every room in the rail carries its name as visible text" do
    get "/"

    assert_response :success
    Conversation::CHANNELS.each_key do |slug|
      assert_select "nav.messenger_rail a.messenger_rail_room .messenger_rail_name", text: I18n.t("channels.name.#{slug}", locale: :nb)
    end
    assert_select "nav.messenger_rail .visually_hidden", text: "#brgen", count: 0
  end

  test "only the wide rail hides the name" do
    css = Rails.root.join("app/assets/stylesheets/_brgen_messenger.scss").read
    wide = css[/@media \(min-width: 1280px\) \{.*?\n\}/m]

    assert_match(/\.messenger_rail_name \{[^}]*clip-path: inset\(50%\)/, wide)
    refute_match(/\.messenger_rail_name \{[^}]*clip-path/, css.sub(wide, ""))
  end
end
