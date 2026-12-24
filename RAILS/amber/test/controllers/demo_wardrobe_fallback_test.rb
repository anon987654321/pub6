# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

class DemoWardrobeFallbackTest < ActionDispatch::IntegrationTest
  test "a stale demo item link falls back to the wardrobe index with the state named" do
    Amber::DemoWardrobe.stub(:available?, false) do
      get demo_wardrobe_item_path(1)

      assert_redirected_to demo_wardrobe_path
      assert_equal I18n.t("flash.demo_wardrobe_unavailable"), flash[:alert]
    end
  end

  test "the index still renders the looks page when the demo is unavailable" do
    Amber::DemoWardrobe.stub(:available?, false) do
      get demo_wardrobe_path

      assert_response :success
    end
  end
end
