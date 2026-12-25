# frozen_string_literal: true

require "test_helper"

# Who may open a live stream. The channel test stubs the connection, so this is
# the one place the decision itself is exercised: a soft guest the page built is
# an identified connection, and a session value can never promote itself into a
# member's account.
class ApplicationCable::ConnectionTest < ActionCable::Connection::TestCase
  def user(guest:)
    User.strict_loading(false).create!(
      email_address: "cable-#{SecureRandom.hex(4)}@example.test", password: "password", guest: guest
    )
  end

  test "a soft guest remembered by the session connects as that guest" do
    guest = user(guest: true)

    connect session: { guest_user_id: guest.id }

    assert_equal guest.id, connection.current_user.id
  end

  test "a member's id in the guest slot is refused" do
    member = user(guest: false)

    assert_reject_connection { connect session: { guest_user_id: member.id } }
  end

  test "a request with no session and no guest is refused" do
    assert_reject_connection { connect session: {} }
  end
end
