# frozen_string_literal: true

require "test_helper"

# Ownership is decided by foreign key: a record a controller found by id has
# no user loaded, and reading one under strict loading raised.
class ApplicationPolicyOwnerTest < ActiveSupport::TestCase
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.current_tenant = @city
    @seller = User.strict_loading(false).create!(
      email_address: "owner_policy_seller@brgen.no", password: "password123", city: @city
    )
    @stranger = User.strict_loading(false).create!(
      email_address: "owner_policy_stranger@brgen.no", password: "password123", city: @city
    )
    category = Marketplace::Category.create!(name: "Diverse-#{SecureRandom.hex(3)}")
    @listing_id = Marketplace::Listing.create!(
      user: @seller, title: "Ting", category:, price_cents: 10_000, status: "active"
    ).id
  end

  teardown { ActsAsTenant.current_tenant = nil }

  def policy(user) = Marketplace::ListingPolicy.new(user, Marketplace::Listing.find(@listing_id))

  test "the seller owns a listing loaded by id" do
    assert policy(@seller).update?
  end

  test "another user and a guest do not" do
    refute policy(@stranger).update?
    refute policy(nil).update?
  end
end
