# frozen_string_literal: true

require "test_helper"
require_relative "../../../__shared/test/guest_users"

# amber schedules the shared guest prune too, but has no messenger and so no
# ConversationParticipant. The job raised NameError on every run in production.
class PruneGuestUsersJobTest < ActiveSupport::TestCase
  include GuestUsers

  test "prunes a stale guest in an app without conversations" do
    stale = build_guest(created_at: 30.days.ago)
    recent = build_guest(created_at: 1.hour.ago)

    Shared::PruneGuestUsersJob.perform_now

    refute User.exists?(stale.id), "stale sessionless guest should be pruned"
    assert User.exists?(recent.id), "a guest younger than the window is still in use"
  end
end
