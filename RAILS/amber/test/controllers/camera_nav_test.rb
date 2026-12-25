# frozen_string_literal: true

require "test_helper"

# Amber's mobile chrome is one camera button, not the dot navigation brgen uses.
class CameraNavTest < ActionDispatch::IntegrationTest
  test "a guest's camera leads to sign in and no dot navigation renders" do
    get posts_path
    assert_response :success
    assert_select "nav#app-tab-bar a.amber_camera_button[href=?]", new_session_path
    assert_select "nav#app-tab-bar svg use[href=?]", "#icon-camera"
    assert_select ".dot_nav", 0
  end

  test "a member's camera leads to the add-item page, which carries the burst camera" do
    user = User.strict_loading(false).create!(email_address: "cam-#{SecureRandom.hex(4)}@example.test", password: "password")
    post session_path, params: { email_address: user.email_address, password: "password" }
    get posts_path
    assert_select "nav#app-tab-bar a.amber_camera_button[href=?]", new_item_path
    get new_item_path
    assert_select "[data-controller~='camera-burst']"
  end
end
