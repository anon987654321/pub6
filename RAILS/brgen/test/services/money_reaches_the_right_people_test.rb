# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

class MoneyReachesTheRightPeopleTest < ActionDispatch::IntegrationTest
  KEYS = %w[VIPPS_EPAYMENT_CLIENT_ID VIPPS_EPAYMENT_CLIENT_SECRET VIPPS_MSN VIPPS_SUBSCRIPTION_KEY].freeze

  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.current_tenant = @city
    host! "brgen.no"
    @saved = KEYS.to_h { [ _1, ENV[_1] ] }
    KEYS.each { ENV[_1] = "test" }
    @seller = person("selger")
    @buyer = person("kjoper")
  end

  teardown do
    @saved.each { |key, value| value.nil? ? ENV.delete(key) : ENV[key] = value }
    ActsAsTenant.current_tenant = nil
  end

  def person(tag)
    User.strict_loading(false).create!(email_address: "#{tag}-#{SecureRandom.hex(4)}@brgen.no", password: "password123", city: @city)
  end

  def paid_order(store: nil)
    category = Marketplace::Category.create!(name: "Sko", slug: "sko-#{SecureRandom.hex(4)}")
    listing = Marketplace::Listing.create!(user: @seller, city: @city, category:, store:, title: "Sko", price_cents: 25_000, stock: 5)
    listing.orders.create!(buyer: @buyer, price_cents: 25_000, quantity: 1).tap do |order|
      order.update!(payment_status: "paid", status: "paid", payment_provider: "vipps", paid_at: Time.current,
                    payment_reference: "brgen-order-#{order.id}-ff")
    end
  end

  test "the reserved money is taken once the parcel has gone, and once" do
    waiting = paid_order
    gone = paid_order
    gone.ship!(tracking_code: "T1", carrier: "Posten")
    sent = []
    api = ->(verb, path, idempotency_key: nil, body: nil) { sent << [ verb, path, idempotency_key, body ]; {} }

    Marketplace::Payments::VippsRefund.stub(:call_api, api) { 2.times { VippsCaptureJob.perform_now } }

    amount = { modificationAmount: { currency: "NOK", value: 25_000 } }
    assert_equal [ [ :post, "#{gone.payment_reference}/capture", "brgen-order-#{gone.id}-capture", amount ] ], sent
    assert gone.reload.payment_captured_at
    assert_nil waiting.reload.payment_captured_at
  end

  test "a capture Vipps refuses is tried again" do
    order = paid_order
    order.ship!
    refusal = ->(*, **) { raise Marketplace::Payments::ProviderError, "503" }
    Marketplace::Payments::VippsRefund.stub(:call_api, refusal) { VippsCaptureJob.perform_now }
    assert_nil order.reload.payment_captured_at

    Marketplace::Payments::VippsRefund.stub(:call_api, {}) { VippsCaptureJob.perform_now }
    assert order.reload.payment_captured_at
  end

  test "giving back one line never cancels a whole basket's reservation" do
    reservation = { "aggregate" => { "authorizedAmount" => { "value" => 90_000 }, "capturedAmount" => { "value" => 0 } } }
    Marketplace::Payments::VippsRefund.stub(:call_api, reservation) do
      assert_raises(Marketplace::Payments::ProviderError) do
        Marketplace::Payments::VippsRefund.submit!(order: paid_order, idempotency_key: "k")
      end
    end
  end

  test "whoever pays for the last one second gets the money back" do
    order = paid_order
    order.update_columns(payment_status: "pending", status: "pending_payment", paid_at: nil)
    Marketplace::Listing.where(id: order.listing_id).update_all(stock: 0)
    reserved = { "aggregate" => { "authorizedAmount" => { "value" => 25_000 }, "capturedAmount" => { "value" => 0 } } }

    Marketplace::Payments::VippsRefund.stub(:call_api, reserved) do
      Webhooks::PaymentPaid.mark_paid!(Webhooks::PaymentPaid.find_order_by_id(order.id), reference: order.payment_reference)
    end

    assert_equal %w[refunded cancelled], order.reload.values_at(:payment_status, :fulfilment_status)
    assert Notification.exists?(user: @buyer, title: I18n.t("marketplace.order_notification.sold_out", locale: :nb))
  end

  test "a basket with a sold-out line is refunded whole and its lines go back to the cart" do
    lines = [ paid_order, paid_order ]
    address = Marketplace::Address.create!(user: @buyer, recipient: "K", line1: "Vei 1", postcode: "5003", city_name: "Bergen")
    lines.each { |order| order.update_columns(payment_status: "unpaid", status: "pending", paid_at: nil) }
    basket = Marketplace::Checkout.create_from_cart!(buyer: @buyer, address:, orders: lines)
    basket.mark_payment_pending!(provider: "stripe", reference: "cs_basket")
    Marketplace::Listing.where(id: lines.last.listing_id).update_all(stock: 0)

    sent = nil
    Marketplace::Payments::StripeRefund.stub(:submit!, ->(order:) { sent = order.total_cents }) do
      Webhooks::PaymentPaid.mark_paid!(Webhooks::PaymentPaid.find_checkout_by_id(basket.id), reference: "cs_basket")
    end

    assert_equal 50_000, sent
    assert_equal "cancelled", basket.reload.status
    assert_equal 2, Marketplace::Order.cart_lines.where(buyer: @buyer).count
  end

  test "a private sale owes no shop's partner a commission" do
    owner = person("butikk")
    store = Marketplace::Store.create!(owner:, name: "Butikk", slug: "b-#{SecureRandom.hex(4)}", active: true)
    program = Partner::Program.create!(store:, city: @city, name: "Program", status: "open", commission_model: "cpa_percent",
                                       commission_rate: 500, attribution_hours: 24, hold_days: 7)
    membership = Partner::Membership.create!(program:, user: person("partner"), status: "approved")
    Partner::Click.create!(membership:, user: @buyer, occurred_at: Time.current, expires_at: 1.day.from_now)

    assert_not PartnerMarketing.attribute_order!(paid_order, visitor_digest: nil).attributed?
  end

  test "signing up on a city's site puts the reader on that city's list" do
    address = "leser-#{SecureRandom.hex(4)}@brgen.no"
    post email_subscriptions_path, params: { email_subscription: { email: address, agreed_to_marketing: "1" } }
    assert_equal @city.slug, EmailSubscription.find_by!(email: address).city
  end

  test "a letter composed again after it went out is not sent again" do
    Shared::NewsletterVisuals.stub(:hero_for, nil) do
      Shared::NewsletterVisuals.stub(:artworks_for, []) do
        edition = NewsletterEditionBuilder.compose_daily!(city: @city.slug).first
        edition.update!(sent_at: Time.current)
        NewsletterEditionBuilder.compose_daily!(city: @city.slug)
        assert edition.reload.sent_at
      end
    end
  end
end
