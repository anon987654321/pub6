# frozen_string_literal: true

require "test_helper"

# A disappearing message is timed by a job that names the message by id. The
# job is queued after the commit, so a send that rolls back leaves no timer
# aimed at a row that never existed.
class MessageExpiryCommitTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    ActsAsTenant.current_tenant = City.find_by!(domain: "brgen.no")
    @a = User.strict_loading(false).create!(email_address: "expiry_a@brgen.no", password: "password123", username: "expiry_a", guest: false)
    b = User.strict_loading(false).create!(email_address: "expiry_b@brgen.no", password: "password123", username: "expiry_b", guest: false)
    @conversation = Conversation.find_or_create_direct(@a, b)
  end

  teardown { ActsAsTenant.current_tenant = nil }

  test "a rolled-back send queues no expiry timer" do
    assert_no_enqueued_jobs only: MessageExpirationJob do
      Message.transaction do
        Message.create!(conversation: @conversation, sender: @a, content: "Borte", message_type: "text", expires_at: 1.hour.from_now)
        raise ActiveRecord::Rollback
      end
    end
  end

  test "a committed send queues one expiry timer" do
    assert_enqueued_jobs 1, only: MessageExpirationJob do
      Message.create!(conversation: @conversation, sender: @a, content: "Blir", message_type: "text", expires_at: 1.hour.from_now)
    end
  end
end
