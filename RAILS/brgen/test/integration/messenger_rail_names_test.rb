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
    Conversation::CHANNELS.each_value do |spec|
      assert_select "nav.messenger-rail a.messenger-rail-room .messenger-rail-name", text: spec[:name]
    end
    assert_select "nav.messenger-rail .visually-hidden", text: "#brgen", count: 0
  end

  test "only the wide rail hides the name" do
    css = Rails.root.join("app/assets/stylesheets/_brgen_messenger.scss").read
    wide = css[/@media \(min-width: 1280px\) \{.*?\n\}/m]

    assert_match(/\.messenger-rail-name \{[^}]*clip-path: inset\(50%\)/, wide)
    refute_match(/\.messenger-rail-name \{[^}]*clip-path/, css.sub(wide, ""))
  end
end
