# frozen_string_literal: true

require "test_helper"

# An ownership guard that compares Current.user with a belongs_to read off a
# strict-loaded record raises StrictLoadingViolationError before the comparison
# happens: the guard never runs, so it denies everyone, the owner included.
# Comparing the foreign key instead is the fix this pins.
class OwnerAuthorizationTest < ActionDispatch::IntegrationTest
  TEST_PASSWORD = ENV.fetch("BRGEN_TEST_PASSWORD") { SecureRandom.hex(16) }

  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    host! "brgen.no"
  end

  teardown { ActsAsTenant.current_tenant = nil }

  def user(prefix)
    User.strict_loading(false).create!(
      email_address: "#{prefix}-#{SecureRandom.hex(4)}@brgen.no",
      password: TEST_PASSWORD, city: @city,
    )
  end

  def sign_in(user)
    post session_path, params: { email_address: user.email_address, password: TEST_PASSWORD }
  end

  def community_owned_by(owner)
    Community.create!(name: "Own #{SecureRandom.hex(3)}", slug: "own-#{SecureRandom.hex(4)}", user: owner)
  end

  test "the owner reaches the edit form for their own community" do
    ActsAsTenant.with_tenant(@city) do
      owner = user("owner")
      community = community_owned_by(owner)
      sign_in(owner)

      get edit_community_path(community)

      assert_response :success
    end
  end

  test "a stranger is turned away from someone else's community" do
    ActsAsTenant.with_tenant(@city) do
      owner = user("owner")
      stranger = user("stranger")
      community = community_owned_by(owner)
      sign_in(stranger)

      get edit_community_path(community)

      assert_redirected_to community_path(community)
    end
  end

  test "a stranger cannot update someone else's community" do
    ActsAsTenant.with_tenant(@city) do
      owner = user("owner")
      stranger = user("stranger")
      community = community_owned_by(owner)
      original = community.name
      sign_in(stranger)

      patch community_path(community), params: { community: { name: "Seized" } }

      assert_equal original, community.reload.name,
                   "only the owner may rename a community"
    end
  end

  test "the owner can update their own community" do
    ActsAsTenant.with_tenant(@city) do
      owner = user("owner")
      community = community_owned_by(owner)
      sign_in(owner)

      patch community_path(community), params: { community: { name: "Renamed by owner" } }

      assert_equal "Renamed by owner", community.reload.name
    end
  end
end
