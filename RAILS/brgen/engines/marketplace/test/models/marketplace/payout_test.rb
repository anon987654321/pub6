# frozen_string_literal: true

require "test_helper"

# The payout release contract is typed on the OutOfStockError precedent: the
# controller used to classify the held guard by matching the message substring
# "held", so rewording the raise or any unrelated ArgumentError carrying the
# word changed what a seller was told about their money.
class Marketplace::PayoutTest < ActiveSupport::TestCase
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    ActsAsTenant.current_tenant = City.find_by!(domain: "brgen.no")
  end

  teardown { ActsAsTenant.current_tenant = nil }

  test "release! raises the typed held error while the return window is open" do
    payout = Marketplace::Payout.new(status: "pending", amount_cents: 499_00, currency: "NOK")

    error = assert_raises(Marketplace::PayoutHeldError) { payout.release! }
    assert_match(/held until the return window/, error.message)
  end

  test "a sent payout raises the typed not-pending error, not the held one" do
    payout = Marketplace::Payout.new(status: "sent", amount_cents: 499_00, currency: "NOK")

    error = assert_raises(Marketplace::PayoutNotPendingError) { payout.release! }
    assert_kind_of ArgumentError, error
    assert_equal "payout is not pending", error.message
    refute error.is_a?(Marketplace::PayoutHeldError)
  end
end
