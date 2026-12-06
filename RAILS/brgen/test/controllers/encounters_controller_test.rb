# frozen_string_literal: true

require "test_helper"

# A guest asks without an account, the second ask pairs both, and the
# waiting page walks its reader into the conversation.
class EncountersControllerTest < ActionDispatch::IntegrationTest
  TEST_PASSWORD = "password123"

  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    host! "brgen.no"
    @city = City.find_by!(domain: "brgen.no")
    # Encounter.pair! runs outside any request in these tests, so the city
    # tenant that Conversation.find_or_create_direct needs is set here.
    ActsAsTenant.current_tenant = @city
  end

  teardown { ActsAsTenant.current_tenant = nil }

  def walk_in(prefix)
    User.create!(email_address: "#{prefix}-#{SecureRandom.hex(4)}@brgen.no",
                 password: TEST_PASSWORD, city: @city)
  end

  test "a guest asks and waits, then walks into the conversation when a stranger asks" do
    post encounters_path
    assert_redirected_to waiting_encounters_path

    stranger = walk_in("walk-in")
    match = Encounter.pair!(stranger)
    assert_equal Encounter::MATCHED, match.status

    get waiting_encounters_path
    assert_redirected_to match.chat
  end

  test "a visitor who never asked is sent to nearby rather than made to wait" do
    assert_no_difference -> { Encounter.count } do
      get waiting_encounters_path
    end
    assert_redirected_to nearby_path
  end

  test "the second ask pairs immediately" do
    first = walk_in("first")
    Encounter.pair!(first)

    post encounters_path
    match = Encounter.matched.order(:created_at).last
    assert_redirected_to match.chat
    assert_equal first.id, match.partner_id
  end

  test "a guest can leave the wait" do
    post encounters_path
    assert_redirected_to waiting_encounters_path

    delete encounters_path
    assert_redirected_to nearby_path
    assert_empty Encounter.waiting
  end
end
