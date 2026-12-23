# frozen_string_literal: true

require "test_helper"

# A signature check has two ways to be wrong and only one of them is loud.
# Failing closed means orders never reach paid and someone eventually notices;
# failing open means anyone who can reach the URL can mark an order paid, and
# nothing notices at all. Both directions are pinned here.
class Webhooks::StripeControllerTest < ActionDispatch::IntegrationTest
  SECRET = "whsec_test_secret"

  def sign(payload, secret: SECRET, timestamp: Time.now.to_i)
    digest = OpenSSL::HMAC.hexdigest("SHA256", secret, "#{timestamp}.#{payload}")
    "t=#{timestamp},v1=#{digest}"
  end

  def event(payment_status: "paid", reference: nil)
    {
      type: "checkout.session.completed",
      data: { object: { payment_status:, client_reference_id: reference } },
    }.to_json
  end

  def post_event(payload, header)
    post webhooks_stripe_path, params: payload,
                               headers: { "Stripe-Signature" => header, "CONTENT_TYPE" => "application/json" }
  end

  setup { ENV["STRIPE_WEBHOOK_SECRET"] = SECRET }
  teardown { ENV.delete("STRIPE_WEBHOOK_SECRET") }

  test "rejects when the signing secret is unset" do
    ENV.delete("STRIPE_WEBHOOK_SECRET")
    payload = event
    post_event(payload, sign(payload))
    assert_response :unauthorized
  end

  test "rejects a missing signature header" do
    post_event(event, "")
    assert_response :unauthorized
  end

  test "rejects a signature computed with the wrong secret" do
    payload = event
    post_event(payload, sign(payload, secret: "whsec_wrong"))
    assert_response :unauthorized
  end

  # The signature covers the raw bytes. A body altered after signing must not
  # verify, or the signature is decorative.
  test "rejects a body altered after signing" do
    header = sign(event)
    post_event(event(reference: "order_id:999"), header)
    assert_response :unauthorized
  end

  test "rejects a signature outside the timestamp tolerance" do
    payload = event
    stale = Time.now.to_i - Shared::StripeSignature::TOLERANCE_SECONDS - 60
    post_event(payload, sign(payload, timestamp: stale))
    assert_response :unauthorized
  end

  test "accepts a correctly signed event" do
    payload = event
    post_event(payload, sign(payload))
    assert_response :ok
  end

  # Stripe sends every valid v1 during a signing-secret rotation, and the old
  # one comes first. Accepting only the first would break every rotation.
  test "accepts when a valid signature follows an invalid one" do
    payload = event
    timestamp = Time.now.to_i
    good = OpenSSL::HMAC.hexdigest("SHA256", SECRET, "#{timestamp}.#{payload}")
    post_event(payload, "t=#{timestamp},v1=#{'0' * good.length},v1=#{good}")
    assert_response :ok
  end

  def paid_listing_setup
    seller = User.create!(email_address: "sw_seller@example.com", password: "secret1234")
    @buyer = User.create!(email_address: "sw_buyer@example.com", password: "secret1234")
    @category = Marketplace::Category.create!(name: "Probe", slug: "probe-#{SecureRandom.hex(4)}")
    @listing = Marketplace::Listing.create!(title: "Stripe probe", price_cents: 1000, user: seller, category: @category)
  end

  test "a signed session pays the order its client reference names" do
    paid_listing_setup
    order = Marketplace::Order.create!(listing: @listing, buyer: @buyer)
    payload = { type: "checkout.session.completed",
                data: { object: { id: "cs_probe", payment_status: "paid", client_reference_id: "order_id:#{order.id}" } } }.to_json

    post_event(payload, sign(payload))
    assert_response :ok
    assert_equal "paid", order.reload.payment_status
    assert_equal "cs_probe", order.payment_reference
  end

  # A session still settling (bank debit) is completed but not paid.
  test "a completed session that is not yet paid leaves the order unpaid" do
    paid_listing_setup
    order = Marketplace::Order.create!(listing: @listing, buyer: @buyer)
    payload = event(payment_status: "unpaid", reference: "order_id:#{order.id}")

    post_event(payload, sign(payload))
    assert_response :ok
    assert_equal "unpaid", order.reload.payment_status
  end

  def unpaid_event(type, session, order)
    { type:, data: { object: { id: session, payment_status: "unpaid", client_reference_id: "order_id:#{order.id}" } } }.to_json
  end

  test "an expired session gives the order back for another attempt" do
    paid_listing_setup
    order = Marketplace::Order.create!(listing: @listing, buyer: @buyer)
    order.mark_payment_pending!(provider: "stripe", reference: "cs_left")
    assert_not order.reload.startable?

    payload = unpaid_event("checkout.session.expired", "cs_left", order)
    post_event(payload, sign(payload))

    assert_response :ok
    assert_equal "failed", order.reload.payment_status
    assert_predicate order, :startable?
    assert_includes Marketplace::Order.cart_lines, order
  end

  test "an older session's expiry leaves the current attempt alone" do
    paid_listing_setup
    order = Marketplace::Order.create!(listing: @listing, buyer: @buyer)
    order.mark_payment_pending!(provider: "stripe", reference: "cs_new")

    payload = unpaid_event("checkout.session.expired", "cs_old", order)
    post_event(payload, sign(payload))

    assert_response :ok
    assert_equal "pending", order.reload.payment_status
  end

  # A replayed event must not reopen what has since been refunded.
  test "a refunded order stays refunded when the event is replayed" do
    paid_listing_setup
    order = Marketplace::Order.create!(listing: @listing, buyer: @buyer)
    order.update!(payment_status: "refunded", status: "paid")
    payload = event(reference: "order_id:#{order.id}")

    post_event(payload, sign(payload))
    assert_response :ok
    assert_equal "refunded", order.reload.payment_status
  end

  test "reports malformed json as a bad request rather than a server error" do
    payload = "{not json"
    post_event(payload, sign(payload))
    assert_response :bad_request
  end

  # The subscription half of the endpoint had only service-level coverage:
  # Shared::StripeBilling.handle was called directly, so nothing proved the
  # HTTP contract itself — that a signed subscription event is dispatched to
  # billing (not the marketplace payment path) and answered 200, and that a
  # sync whose user or plan is missing still answers 200 (Stripe will not
  # redeliver) while the raw object lands in the dead letter.
  def subscription_event(id: "sub_http_1", status: "active", user_id: nil, plan: "brgen_business_presence")
    {
      type: "customer.subscription.updated",
      data: { object: {
        id: id, status: status, customer: "cus_http_1", cancel_at_period_end: false,
        items: { data: [ { current_period_end: 30.days.from_now.to_i } ] },
        metadata: { plan: plan, user_id: user_id&.to_s }
      } },
    }.to_json
  end

  test "a signed subscription event grants the entitlement through the endpoint" do
    user = User.create!(email_address: "sub_http@example.com", password: "secret1234")
    payload = subscription_event(user_id: user.id)

    assert_difference -> { Shared::BillingSubscription.count }, 1 do
      post_event(payload, sign(payload))
    end
    assert_response :ok
    subscription = Shared::BillingSubscription.find_by(stripe_subscription_id: "sub_http_1")
    assert_not_nil subscription, "the granted subscription must be readable for entitlements"
    assert_equal user.id, subscription.user_id
  end

  test "a subscription event for an unknown user answers 200 and dead-letters" do
    payload = subscription_event(id: "sub_http_orphan", user_id: nil)

    # Stripe answered 200 on the drop and will not redeliver: without this
    # assert the money event would vanish silently, which is exactly what the
    # dead letter exists to prevent.
    assert_difference -> { Shared::BillingSyncDrop.count }, 1 do
      post_event(payload, sign(payload))
    end
    assert_response :ok
    drop = Shared::BillingSyncDrop.find_by!(stripe_subscription_id: "sub_http_orphan")
    assert_equal "user_missing", drop.reason
    assert_equal JSON.parse(payload).dig("data", "object"), drop.object
  end
end
