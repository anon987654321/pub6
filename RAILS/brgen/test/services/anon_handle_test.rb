# frozen_string_literal: true

require "test_helper"

# The handle was a plain digest of the user id, so anyone who knew a member's id
# could work out which handle in an anonymous room was theirs.
class AnonHandleTest < ActiveSupport::TestCase
  test "a handle stays the same for a person and cannot be computed from their id" do
    person = User.new(id: 42)
    code = Shared::AnonHandle.for(person)[/\h{4}\z/]

    assert_equal Shared::AnonHandle.for(person), Shared::AnonHandle.for(person)
    refute_equal Digest::SHA1.hexdigest("42")[0, 4].upcase, code
  end

  test "a channel's code for a person differs from room to room" do
    rooms = [ 1, 2 ].map { |id| Conversation.new(id:, slug: "brgen") }

    assert_equal 2, rooms.map { |room| room.member_key(42) }.uniq.size
    assert_equal 42, Conversation.new(id: 3).member_key(42)
  end
end
