# frozen_string_literal: true

require "test_helper"

# A conversion is earned once and paid once: a rejected one stays rejected, a
# paid one cannot be rejected or approved again.
class PartnerConversionTransitionsTest < ActiveSupport::TestCase
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.current_tenant = @city
    @seller = person("pct_seller")
    @buyer = person("pct_buyer")
    store = Marketplace::Store.create!(owner: @seller, name: "Boden", slug: "boden-#{SecureRandom.hex(3)}", active: true)
    program = Partner::Program.create!(store:, city: @city, name: "Vennskap", status: "open", commission_model: "cpa_percent",
                                       commission_rate: 550, attribution_hours: 24, hold_days: 7)
    @membership = Partner::Membership.create!(program:, user: person("pct_partner"), status: "approved")
    category = Marketplace::Category.create!(name: "Sko", slug: "sko-#{SecureRandom.hex(4)}")
    @listing = Marketplace::Listing.create!(user: @seller, city: @city, category:, store:, title: "Sko", price_cents: 25_000, stock: 9)
  end

  teardown { ActsAsTenant.current_tenant = nil }

  def person(handle)
    handle = "#{handle}_#{SecureRandom.hex(3)}"
    User.strict_loading(false).create!(email_address: "#{handle}@brgen.no", password: "password123", username: handle,
                                       guest: false, city: @city)
  end

  def conversion(status: "pending", payable_after: 1.day.ago, order: nil)
    order ||= @listing.orders.create!(buyer: @buyer, price_cents: 25_000, quantity: 1)
    Partner::Conversion.create!(membership: @membership, order:, order_value_cents: 25_000, commission_cents: 1_375,
                                payable_after:, status:)
  end

  test "a pending conversion is approved" do
    record = conversion
    record.approve!
    assert_equal "approved", record.reload.status
  end

  test "a rejected conversion cannot be approved again" do
    record = conversion(status: "rejected")
    assert_raises(ArgumentError) { record.approve! }
    assert_equal "rejected", record.reload.status
  end

  test "a paid conversion cannot become payable twice or be rejected" do
    record = conversion(status: "paid")
    assert_raises(ArgumentError) { record.approve! }
    assert_raises(ArgumentError) { record.reject!("late") }
    assert_equal "paid", record.reload.status
  end

  test "approve_ripe! returns how many it approved and leaves unripe ones pending" do
    ripe = conversion
    unripe = conversion(payable_after: 2.days.from_now)

    assert_equal 1, Partner::Conversion.approve_ripe!
    assert_equal "approved", ripe.reload.status
    assert_equal "pending", unripe.reload.status
    assert_equal 0, Partner::Conversion.approve_ripe!
  end
end
