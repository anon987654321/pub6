# frozen_string_literal: true

require "test_helper"

class SavedOrderAndEmptyChoicesTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    host! "brgen.no"
    @user = User.strict_loading(false).create!(email_address: "lagret-#{SecureRandom.hex(4)}@brgen.no",
                                               password: "password123", city: @city)
    post session_path, params: { email_address: @user.email_address, password: "password123" }
  end

  teardown { ActsAsTenant.current_tenant = nil }

  test "the post saved last comes first, however old it is" do
    old, new = ActsAsTenant.with_tenant(@city) do
      [ 3.days.ago, 1.day.ago ].map do |at|
        Post.create!(user: @user, title: "Fra #{at.to_date}", content: "Tekst", city: @city, created_at: at)
      end
    end
    Bookmark.create!(user: @user, post: new, created_at: 2.hours.ago)
    Bookmark.create!(user: @user, post: old, created_at: 1.hour.ago)

    get saved_path

    assert_response :success
    assert_equal [ "post_#{old.id}", "post_#{new.id}" ], css_select("#bookmarks-list turbo-frame").map { |frame| frame["id"] }
  end

  test "a notification form with nothing in it is no error" do
    patch account_notification_preferences_path
    assert_redirected_to account_path

    patch account_notification_preferences_path, params: { preferences: "x" }
    assert_redirected_to account_path
  end
end
