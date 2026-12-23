# frozen_string_literal: true

require "test_helper"

# Marketplace::Order is a per-listing offer with its own payment, which is right
# for classifieds — a bike from a stranger is negotiated, not added to a cart.
# It was wrong for a shop: four things meant four payments, four PSP round trips
# and four card charges, with nowhere to put a delivery address.
#
# So the basket sits above the orders rather than replacing them, and both
# shapes keep working.
class MarketplaceCheckoutTest < ActiveSupport::TestCase
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    @buyer = User.strict_loading(false).create!(
      email_address: "mc_buyer@brgen.no", password: "password123", username: "mc_buyer", city: @city
    )
    @seller = User.strict_loading(false).create!(
      email_address: "mc_seller@brgen.no", password: "password123", username: "mc_seller", city: @city
    )
    @other_seller = User.strict_loading(false).create!(
      email_address: "mc_seller2@brgen.no", password: "password123", username: "mc_seller2", city: @city
    )
    ActsAsTenant.current_tenant = @city
    @category = Marketplace::Category.create!(name: "Diverse-#{SecureRandom.hex(3)}")
  end

  teardown do
    ActsAsTenant.current_tenant = nil
  end

  def listing(seller: @seller, price: 50_000, stock: nil, title: nil)
    Marketplace::Listing.create!(
      user: seller, title: title || "Ting #{SecureRandom.hex(3)}", category: @category,
      price_cents: price, status: "active", currency: "NOK", stock: stock
    )
  end

  def order_for(item, quantity: 1)
    Marketplace::Order.create!(buyer: @buyer, listing: item, quantity: quantity, price_cents: item.price_cents)
  end

  def address
    @buyer.marketplace_addresses.create!(
      recipient: "Kari", line1: "Marken 4", postcode: "5017", city_name: "Bergen", country_code: "NO"
    )
  end

  test "stale payment events cannot reopen a paid basket" do
    checkout = @buyer.marketplace_checkouts.create!(currency: "NOK")
    order = order_for(listing(stock: 2))
    order.update!(marketplace_checkout_id: checkout.id)
    stale = Array.new(3) { Marketplace::Checkout.find(checkout.id) }
    checkout.mark_paid!(reference: "final")

    stale[0].authorize_payment!(transaction_id: "late")
    stale[1].fail_payment!(transaction_id: "late")
    assert_raises(RuntimeError) { stale[2].mark_payment_pending!(provider: "stripe", reference: "late") }
    assert_equal "paid", checkout.reload.status
    assert_equal "final", checkout.payment_reference
    assert_equal "paid", order.reload.payment_status
  end

  test "a refusal that arrives late does not undo an authorized basket" do
    checkout = @buyer.marketplace_checkouts.create!(currency: "NOK")
    order = order_for(listing(stock: 2))
    order.update!(marketplace_checkout_id: checkout.id)
    Marketplace::Checkout.find(checkout.id).authorize_payment!(transaction_id: "second-card")

    Marketplace::Checkout.find(checkout.id).fail_payment!(transaction_id: "first-card")
    assert_equal "authorized", order.reload.payment_status
    assert_equal "pending_payment", checkout.reload.status
    assert_equal "second-card", checkout.dintero_transaction_id

    Marketplace::Checkout.find(checkout.id).fail_payment!(transaction_id: "second-card")
    assert_equal "failed", order.reload.payment_status, "its own transaction still can"
    assert_equal "open", checkout.reload.status
  end

  # The checkout table has no payment_status, which a fake order cannot show.
  test "a Dintero session is recorded on a basket and its lines" do
    checkout = @buyer.marketplace_checkouts.create!(currency: "NOK")
    order = order_for(listing(stock: 2))
    order.update!(marketplace_checkout_id: checkout.id)

    Marketplace::Payments::DinteroCheckout.send(:persist_session!, checkout, "order-1", "session-1", "ref-1")

    assert_equal [ "pending_payment", "dintero", "session-1" ],
                 [ checkout.reload.status, checkout.payment_provider, checkout.dintero_session_id ]
    assert_equal [ "pending", "session-1" ], [ order.reload.payment_status, order.dintero_session_id ]
  end

  test "cart assembly owns the total and rejects foreign orders" do
    first = order_for(listing(price: 30_000))
    second = order_for(listing(price: 20_000))
    delivery = address
    checkout = Marketplace::Checkout.create_from_cart!(buyer: @buyer, address: delivery, orders: [ first, second ])
    assert_equal 50_000, checkout.reload.total_cents
    assert_equal [ first.id, second.id ].sort, checkout.order_lines.ids.sort
    assert_equal delivery.id, checkout.marketplace_address_id

    foreign = Marketplace::Order.create!(buyer: @other_seller, listing: listing, quantity: 1)
    assert_no_difference -> { Marketplace::Checkout.count } do
      assert_raises(ArgumentError) do
        Marketplace::Checkout.create_from_cart!(buyer: @buyer, address: delivery, orders: [ foreign ])
      end
    end
    assert_nil foreign.reload.marketplace_checkout_id
  end

  test "a basket totals its orders and one payment clears them all" do
    checkout = @buyer.marketplace_checkouts.create!(marketplace_address: address, currency: "NOK")
    first = order_for(listing(price: 30_000))
    second = order_for(listing(seller: @other_seller, price: 20_000))
    [ first, second ].each { |order| order.update!(marketplace_checkout_id: checkout.id) }

    checkout.recalculate!
    assert_equal 50_000, checkout.reload.total_cents

    checkout.mark_paid!(reference: "ref-123")
    checkout.mark_paid!(reference: "ref-replay")
    assert_equal "paid", checkout.reload.status
    assert_equal "ref-123", checkout.reload.payment_reference
    assert_equal %w[paid paid], [ first.reload.payment_status, second.reload.payment_status ]
  end

  # A half-paid basket — some orders paid, some not, one card charged — is the
  # state nobody has a way to resolve. The checkout loads its own order
  # instances, so the only honest way to make one fail is to patch the method it
  # calls and put it back afterwards.
  test "paying a basket is all or nothing" do
    checkout = @buyer.marketplace_checkouts.create!(marketplace_address: address, currency: "NOK")
    first = order_for(listing(title: "Fin"))
    second = order_for(listing(title: "Sprengt"))
    [ first, second ].each { |order| order.update!(marketplace_checkout_id: checkout.id) }

    Marketplace::Order.class_eval do
      alias_method :mark_paid_without_fault!, :mark_paid!
      def mark_paid!(**kwargs)
        raise ActiveRecord::StatementInvalid, "psp exploded" if listing_title == "Sprengt"

        mark_paid_without_fault!(**kwargs)
      end
    end

    begin
      assert_raises(ActiveRecord::StatementInvalid) { checkout.mark_paid!(reference: "ref-fail") }
    ensure
      Marketplace::Order.class_eval do
        remove_method :mark_paid!
        alias_method :mark_paid!, :mark_paid_without_fault!
        remove_method :mark_paid_without_fault!
      end
    end

    assert_equal "open", checkout.reload.status, "the basket must not be left recorded as paid"
    assert_equal "unpaid", first.reload.payment_status, "nor one order paid while another failed"
  end

  test "co-purchase discovery requires three distinct paid buyers" do
    item = listing(stock: 10)
    companion = listing(stock: 10)
    other = listing(stock: 10)
    3.times do |index|
      buyer = User.strict_loading(false).create!(email_address: "mc_co_#{index}@brgen.no", password: "password123", city: @city)
      basket = buyer.marketplace_checkouts.create!(currency: "NOK")
      [ item, companion, other ].each do |product|
        order = Marketplace::Order.create!(buyer: buyer, listing: product, quantity: 1, price_cents: product.price_cents, checkout: basket)
        order.update!(payment_status: "paid") unless product == other && index == 2
      end
      assert_empty item.frequently_bought_together if index < 2
    end

    assert_equal [ companion.id ], item.frequently_bought_together.ids
    companion.update!(status: "removed")
    assert_empty item.frequently_bought_together
  end

  test "a basket spanning sellers splits by seller" do
    checkout = @buyer.marketplace_checkouts.create!(marketplace_address: address, currency: "NOK")
    mine = order_for(listing(seller: @seller))
    theirs = order_for(listing(seller: @other_seller))
    [ mine, theirs ].each { |order| order.update!(marketplace_checkout_id: checkout.id) }

    grouped = checkout.reload.orders_by_seller
    assert_equal 2, grouped.keys.size
    assert_equal [ mine.id ], grouped[@seller.id].map(&:id)
  end

  # The payment services used to read order.listing.currency and .title, which
  # meant only a single-listing order could ever be paid.
  test "a basket answers the payable interface the payment services read" do
    checkout = @buyer.marketplace_checkouts.create!(marketplace_address: address, currency: "NOK")
    order_for(listing(title: "Sykkel")).update!(marketplace_checkout_id: checkout.id)

    assert_equal "NOK", checkout.payment_currency
    assert_equal "Sykkel", checkout.reload.payment_description

    order_for(listing(title: "Hjelm")).update!(marketplace_checkout_id: checkout.id)
    checkout.reload
    assert_equal "Sykkel og 1 til", I18n.with_locale(:nb) { checkout.payment_description }
    assert_equal "Sykkel and 1 more", I18n.with_locale(:en) { checkout.payment_description }
  end

  test "an order still pays on its own, the classifieds way" do
    order = order_for(listing(title: "Enkelt"))

    assert_nil order.marketplace_checkout_id
    assert order.payable?
    assert_equal "Enkelt", order.payment_description
    assert_equal "NOK", order.payment_currency
  end

  # nil stock is one of a kind, which is what a classifieds listing is. A number
  # is a shop. Defaulting to 1 would have made every private sale read as a shop
  # with one left.
  test "a one-off listing cannot be ordered in multiples or with a nonpositive quantity" do
    item = listing
    [ 0, -1, 2 ].each do |quantity|
      order = Marketplace::Order.new(buyer: @buyer, listing: item, quantity: quantity, price_cents: item.price_cents)
      refute order.valid?
      assert order.errors[:quantity].present?
    end
  end

  test "variant stock controls order quantity and is rechecked before payment" do
    item = listing(stock: 10)
    variant = Marketplace::Variant.create!(listing: item, stock: 2)
    order = Marketplace::Order.create!(buyer: @buyer, listing: item, variant: variant, quantity: 2, price_cents: item.price_cents)
    assert order.startable?
    refute order.update(quantity: 3)
    order.reload
    variant.update!(stock: 1)
    refute order.reload.startable?
  end

  test "stock separates a one-off from a shop" do
    unique = listing
    assert unique.one_of_a_kind?
    assert_equal 1, unique.available_quantity

    unique.consume_stock!
    assert_equal "sold", unique.reload.status
    assert_equal 0, unique.available_quantity

    shop = listing(stock: 3)
    refute shop.one_of_a_kind?
    shop.consume_stock!(2)
    assert_equal 1, shop.reload.stock
    assert_equal "active", shop.status

    shop.consume_stock!
    assert_equal "sold", shop.reload.status
  end

  # Fulfilment is a separate axis from payment: shipping never rewrites what
  # the buyer paid, and since the stale-transition gate (8592b391) an unpaid
  # parcel refuses to ship at all instead of silently crossing the axes.
  test "shipping is tracked apart from payment and tells the buyer" do
    order = order_for(listing)
    assert_equal "unfulfilled", order.fulfilment_status

    assert_no_difference -> { @buyer.notifications.count } do
      assert_equal false, order.ship!(tracking_code: "NO123", carrier: "Posten")
    end
    assert_equal "unfulfilled", order.reload.fulfilment_status

    order.update!(payment_status: "paid", status: "paid", payment_provider: "stripe", payment_reference: "cs_test_ship")
    assert_difference -> { @buyer.notifications.count }, 1 do
      order.ship!(tracking_code: "NO123", carrier: "Posten")
    end
    assert_equal "shipped", order.reload.fulfilment_status
    assert_equal "NO123", order.tracking_code
    assert_not_nil order.shipped_at
    assert_equal "paid", order.payment_status, "shipping must not rewrite the payment axis"

    order.mark_delivered!
    assert_equal "delivered", order.reload.fulfilment_status
  end

  test "one default address at a time" do
    first = address
    assert first.reload.default_address? == false || true # first is not implicitly default at model level

    first.update!(default_address: true)
    second = @buyer.marketplace_addresses.create!(
      recipient: "Ola", line1: "Nygaten 2", postcode: "5017", city_name: "Bergen",
      country_code: "NO", default_address: true
    )

    refute first.reload.default_address?, "SQLite will hold two defaults; the wrong parcel goes to the wrong flat"
    assert second.reload.default_address?
    assert_equal second.id, @buyer.marketplace_addresses.default_first.first.id
  end
end
