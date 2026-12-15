# frozen_string_literal: true

require "test_helper"
require "shared/user_auth_examples"

# The shared auth contract, asserted against this app's own User. The
# assertions live in the engine because every app inherits the same email and
# password columns from the same migrations; the model does not, so the test
# case does.
class UserTest < ActiveSupport::TestCase
  include Shared::UserAuthExamples

  test "master bot is a stable reserved participant" do
    master = User.master_bot

    assert master.bot?
    assert master.guest?
    assert master.master_bot?
    assert_equal "MASTER", master.display_name
    assert_equal master.id, User.master_bot.id
  end

  # The fallback was the part of the email before the @, shown to every member.
  test "a member with no chosen name is never shown by their email" do
    user = User.create!(email_address: "kari.nordmann-#{SecureRandom.hex(3)}@example.com", password: "secret123!")

    assert_equal Shared::AnonHandle.for(user), user.display_name
    refute_includes user.display_name, "kari"
  end
end
