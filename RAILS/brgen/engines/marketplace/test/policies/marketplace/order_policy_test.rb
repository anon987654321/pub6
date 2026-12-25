# frozen_string_literal: true

require "test_helper"

# Only the order's seller updates it. With no user, nil must never equal a seller.
class Marketplace::OrderPolicyTest < ActiveSupport::TestCase
  Person = Struct.new(:id) do
    def present? = true
  end
  Order = Struct.new(:seller, :buyer, :buyer_id)

  setup do
    @seller = Person.new(1)
    @buyer = Person.new(2)
    @order = Order.new(@seller, @buyer, 2)
  end

  test "the seller updates their order" do
    assert Marketplace::OrderPolicy.new(@seller, @order).update?
  end

  test "the buyer does not update it" do
    refute Marketplace::OrderPolicy.new(@buyer, @order).update?
  end

  test "with no user, update is refused even when the order has no seller" do
    refute Marketplace::OrderPolicy.new(nil, @order).update?
    refute Marketplace::OrderPolicy.new(nil, Order.new(nil, @buyer, 2)).update?
  end
end
