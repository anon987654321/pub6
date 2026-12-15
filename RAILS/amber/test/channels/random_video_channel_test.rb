# frozen_string_literal: true

require "test_helper"

# The stranger video signaling layer: a matched pair subscribes and streams
# from one room, the relay addresses messages, and a subscription without a
# live match is rejected.
class RandomVideoChannelTest < ActionCable::Channel::TestCase
  def setup
    @first = User.create!(email_address: "v1-#{SecureRandom.hex(4)}@example.no", password: "password123", age_verified_at: 1.day.ago)
    @second = User.create!(email_address: "v2-#{SecureRandom.hex(4)}@example.no", password: "password123", age_verified_at: 1.day.ago)
    Encounter.pair!(@first)
    Encounter.pair!(@second)
    @encounter = @first.encounters.matched.order(:updated_at).last
  end

  test "a matched pair streams one room" do
    stub_connection(current_user: @first)
    subscribe

    assert subscription.confirmed?
    assert_has_stream @encounter.room
  end

  test "a subscription without a live match is rejected" do
    third = User.create!(email_address: "v3-#{SecureRandom.hex(4)}@example.no", password: "password123", age_verified_at: 1.day.ago)
    stub_connection(current_user: third)
    subscribe

    assert subscription.rejected?
  end

  test "the relay addresses the message without reading it" do
    stub_connection(current_user: @first)
    subscribe

    assert_broadcast_on(@encounter.room,
                        sender: @first.id, "type" => "offer", "payload" => { "sdp" => "x" }) do
      perform :relay, { "type" => "offer", "payload" => { "sdp" => "x" } }
    end
  end

  test "a leaver's peer hears the teardown" do
    stub_connection(current_user: @first)
    subscribe

    assert_broadcast_on(@encounter.room, event: "peer_left", user_id: @first.id) do
      unsubscribe
    end
  end

  # Each side was put in a room named after its own row, so neither heard the other.
  test "both sides of a pairing are in the same room" do
    rooms = [ @first, @second ].map { |user| Encounter.live_pairing(user).room }

    assert_equal rooms.first, rooms.last
  end

  test "the side that waited keeps its room after entering the thread" do
    @encounter.close!
    stub_connection(current_user: @first)
    subscribe

    assert subscription.confirmed?
  end

  test "a matched member whose age is not confirmed is rejected" do
    @first.update!(age_verified_at: nil)
    stub_connection(current_user: @first)
    subscribe

    assert subscription.rejected?
  end
end
