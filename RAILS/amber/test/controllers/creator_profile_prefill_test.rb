# frozen_string_literal: true

require "test_helper"

# The form suggested the email's local part as a public name and address.
class CreatorProfilePrefillTest < ActionDispatch::IntegrationTest
  test "a new creator page suggests nothing taken from the email" do
    user = User.create!(email_address: "kari.nordmann-#{SecureRandom.hex(3)}@example.com", password: "secret123!")
    post session_path, params: { email_address: user.email_address, password: "secret123!" }

    get new_my_creator_profile_path

    assert_response :success
    assert_select "input[name='creator_profile[handle]']" do |fields|
      refute_includes fields.first["value"].to_s, "kari"
      assert_predicate fields.first["value"], :present?
    end
    assert_select "input[name='creator_profile[display_name]']" do |fields|
      refute_includes fields.first["value"].to_s, "kari"
    end
  end
end
