# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

# Paying for takeaway with Vipps: the order page starts the payment, the
# webhook finds the order by its own reference kind and pays it once, and a
# kitchen cancelling a paid order sends the money back. Nothing reaches Vipps.
class TakeawayVippsPaymentTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.current_tenant = @city
    @owner = create_user("tv_owner")
    @diner = create_user("tv_diner")
    @restaurant = Takeaway::Restaurant.create!(
      user: @owner, name: "Kjøkkenet #{SecureRandom.hex(2)}", address: "Torget 2",
      cuisine_type: "Norwegian", city: @city, active: true, min_order_cents: 0
    )
    @soup = Takeaway::MenuItem.create!(restaurant: @restaurant, name: "Fiskesuppe", price_cents: 18_900, available: true)
    @order = place_takeaway_order!(restaurant: @restaurant, user: @diner, item: @soup)
    @order.calculate_totals!
  end

  teardown { ActsAsTenant.current_tenant = nil }

  def create_user(name)
    User.strict_loading(false).create!(
      email_address: "#{name}_#{SecureRandom.hex(2)}@brgen.no", password: "password123",
      username: "#{name}_#{SecureRandom.hex(2)}", guest: false, city: @city
    )
  end

  def sign_in_as(user)
    host! "brgen.no"
    post session_path, params: { email_address: user.email_address, password: "password123" }
    host! "takeaway.brgen.no"
  end

  test "a takeaway reference names its own kind, not a marketplace order's" do
    assert_match(/\Abrgen-takeaway-#{@order.id}-\h{8}\z/, Marketplace::Payments::VippsCheckout.reference_for(@order))
  end

  test "the order page offers Vipps and the button hands the diner to Vipps" do
    sign_in_as(@diner)
    Marketplace::Payments::VippsCheckout.stub(:configured?, true) do
      get takeaway.order_path(@order)
    end
    assert_select "form[action='#{takeaway.pay_order_path(@order)}']"

    started = nil
    start = ->(order:, return_url:) { started = [ order.id, return_url ]; "https://landing.vipps.no/pay/1" }
    Marketplace::Payments::VippsCheckout.stub(:start!, start) do
      post takeaway.pay_order_path(@order)
    end

    assert_redirected_to "https://landing.vipps.no/pay/1"
    assert_equal @order.id, started.first
  end

  test "without Vipps keys the diner is told, and nothing starts" do
    sign_in_as(@diner)
    post takeaway.pay_order_path(@order)

    assert_redirected_to takeaway.order_path(@order)
    assert_equal I18n.t("flash.takeaway.payment_unavailable"), flash[:alert]
  end

  test "the webhook finds the takeaway order and pays it once" do
    reference = "brgen-takeaway-#{@order.id}-ab12cd34"
    @order.mark_payment_pending!(provider: "vipps", reference: reference)

    found = Webhooks::PaymentPaid.find_order_from_vipps_reference(reference)
    assert_equal @order, found
    2.times { Webhooks::PaymentPaid.mark_paid!(Webhooks::PaymentPaid.find_order_from_vipps_reference(reference), reference:) }

    assert_equal "paid", @order.reload.payment_status
    assert_equal 1, Notification.where(user_id: @owner.id, source_type: "Takeaway::Order", source_id: @order.id,
                                       title: I18n.t("takeaway.payment_received_title", id: @order.id)).count
  end

  test "a marketplace reference never resolves to a takeaway order" do
    assert_not_kind_of Takeaway::Order, Webhooks::PaymentPaid.find_order_from_vipps_reference("brgen-order-#{@order.id}-ab12cd34")
  end

  test "a payment reservation locks the ticket and rejects a second start" do
    @order.open_group!
    amount = @order.total_cents
    reference = "brgen-takeaway-#{@order.id}-ab12cd34"

    assert_equal amount, @order.reserve_vipps_payment!(reference:)
    assert_equal "pending", @order.reload.payment_status
    assert_equal reference, @order.payment_reference
    assert_not @order.joinable?
    assert_not @order.cancel!
    assert_raises(Marketplace::Payments::ProviderError) do
      @order.reserve_vipps_payment!(reference: "brgen-takeaway-#{@order.id}-deadbeef")
    end
    assert_equal reference, @order.reload.payment_reference
  end

  test "an unrecorded or superseded takeaway reference cannot resolve to an order" do
    old = "brgen-takeaway-#{@order.id}-abcd1234"
    current = "brgen-takeaway-#{@order.id}-abcd5678"

    assert_nil Webhooks::PaymentPaid.find_order_from_vipps_reference(old)
    @order.reserve_vipps_payment!(reference: old)
    @order.fail_payment!(provider: "vipps")
    @order.reserve_vipps_payment!(reference: current)

    assert_nil Webhooks::PaymentPaid.find_order_from_vipps_reference(old)
    assert_equal @order, Webhooks::PaymentPaid.find_order_from_vipps_reference(current)
  end

  test "expiry leaves unsettled and paid takeaway orders alone" do
    %w[pending paid].each do |payment_status|
      @order.update_columns(payment_status:, expires_at: 1.hour.ago)
      Takeaway::Order.expire_stale_pending!
      assert_equal "pending", @order.reload.status
    end
  end

  test "the kitchen cancelling a paid order returns the money through Vipps" do
    @order.update!(payment_status: "paid", payment_provider: "vipps", payment_reference: "brgen-takeaway-#{@order.id}-ff")
    keys = []
    Marketplace::Payments::VippsRefund.stub(:submit!, ->(order:, idempotency_key:) { keys << idempotency_key; "psp" }) do
      assert @order.cancel!
    end

    assert_equal "refunded", @order.reload.payment_status
    assert_equal [ "brgen-takeaway-#{@order.id}-cancel" ], keys
  end

  test "stale payment updates cannot overwrite a recorded payment" do
    reference = "brgen-takeaway-#{@order.id}-ab12cd34"
    @order.mark_payment_pending!(provider: "vipps", reference:)
    stale = Takeaway::Order.find(@order.id)
    @order.mark_paid!(reference:)
    stale.fail_payment!(provider: "vipps")
    assert_equal "paid", @order.reload.payment_status
    assert_raises(RuntimeError) do
      stale.mark_payment_pending!(provider: "vipps", reference: "replacement")
    end
    assert_equal reference, @order.reload.payment_reference
  end

  test "a stale diner cannot cancel after kitchen confirmation" do
    stale = Takeaway::Order.find(@order.id)
    assert stale.cancellable_by_diner?(@diner)
    assert @order.confirm!
    refute stale.cancel_by_diner!(@diner)
    assert_equal "confirmed", @order.reload.status
  end

  test "a paid order is not the diner's to cancel" do
    @order.update!(payment_status: "paid", payment_provider: "vipps")
    sign_in_as(@diner)

    patch takeaway.order_path(@order), params: { status: "cancelled" }

    assert_equal "pending", @order.reload.status
  end

  test "a refund Vipps refused when the kitchen cancelled is sent by the sweep, once" do
    @order.update!(payment_status: "paid", payment_provider: "vipps", payment_reference: "brgen-takeaway-#{@order.id}-ab12cd34")
    refuse = ->(**) { raise Marketplace::Payments::ProviderError, "timeout" }
    Marketplace::Payments::VippsRefund.stub(:submit!, refuse) { @order.cancel! }
    assert_equal "paid", @order.reload.payment_status

    sent = 0
    Marketplace::Payments::VippsRefund.stub(:submit!, ->(**) { sent += 1 }) { 2.times { TakeawayRefundSweepJob.perform_now } }

    assert_equal 1, sent
    assert_equal "refunded", @order.reload.payment_status
  end
end
