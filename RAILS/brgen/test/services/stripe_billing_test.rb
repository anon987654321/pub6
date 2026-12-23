# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

# Shared::StripeBilling keeps Shared::BillingSubscription in step with the
# subscription events Stripe sends; Shared::Billable reads it back as
# entitlements.
class StripeBillingTest < ActiveSupport::TestCase
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.current_tenant = @city
    @user = User.strict_loading(false).create!(
      email_address: "billing-#{SecureRandom.hex(3)}@brgen.no",
      password: "password123", username: "billing_#{SecureRandom.hex(3)}", city: @city
    )
  end

  teardown { ActsAsTenant.current_tenant = nil }

  def subscription_event(type, status:, id: "sub_1")
    {
      "type" => type,
      "data" => { "object" => {
        "id" => id, "status" => status, "customer" => "cus_1", "cancel_at_period_end" => false,
        "items" => { "data" => [ { "current_period_end" => 30.days.from_now.to_i } ] },
        "metadata" => { "plan" => "brgen_business_presence", "user_id" => @user.id.to_s }
      } },
    }
  end

  test "reconciliation follows pages, ignores duplicate events and reports drift without writes" do
    billing = Shared::StripeBilling
    event = subscription_event("customer.subscription.updated", status: "active")
    billing.handle(event)
    remote = event.dig("data", "object")
    fetch = lambda do |path, query = {}|
      next remote if path == "/subscriptions/sub_1"

      assert_equal "/events", path
      { "data" => [ event.merge("id" => "evt_1") ], "has_more" => !query.key?("starting_after") }
    end
    billing.stub(:get, fetch) do
      assert_equal [ "sub_1" ], billing.reconciliation_ids(since: 1.day.ago)
      assert_empty billing.drift("sub_1")
      remote["status"] = "past_due"
      assert_equal [ :status ], billing.drift("sub_1")
      assert_equal "active", Shared::BillingSubscription.find_by!(stripe_subscription_id: "sub_1").status
    end
  end

  test "a created subscription entitles its user, and a replay writes the same row" do
    event = subscription_event("customer.subscription.created", status: "active")
    2.times { assert Shared::StripeBilling.handle(event) }

    assert_equal 1, Shared::BillingSubscription.where(stripe_subscription_id: "sub_1").count
    assert @user.reload.entitled?(:featured_listings)
    assert_equal "cus_1", @user.stripe_customer_id
  end

  test "past_due and deleted subscriptions stop entitling" do
    Shared::StripeBilling.handle(subscription_event("customer.subscription.created", status: "active"))
    Shared::StripeBilling.handle(subscription_event("customer.subscription.updated", status: "past_due"))
    refute @user.reload.entitled?(:featured_listings)

    Shared::StripeBilling.handle(subscription_event("customer.subscription.deleted", status: "canceled"))
    Shared::StripeBilling.handle(subscription_event("customer.subscription.updated", status: "active"))
    assert_equal "canceled", Shared::BillingSubscription.find_by!(stripe_subscription_id: "sub_1").status, "a late event revives nothing"
    refute @user.reload.entitled?(:featured_listings)
  end

  test "an unknown plan or user writes nothing, and other events are not billing's" do
    event = subscription_event("customer.subscription.created", status: "active")
    event["data"]["object"]["metadata"]["plan"] = "no_such_plan"
    Shared::StripeBilling.handle(event)
    assert_equal 0, Shared::BillingSubscription.count

    refute Shared::StripeBilling.handle({ "type" => "checkout.session.completed", "data" => { "object" => {} } })
  end

  test "a dropped sync is named with everything reconciliation needs" do
    event = subscription_event("customer.subscription.created", status: "active")
    event["data"]["object"]["metadata"]["user_id"] = "0"
    event["data"]["object"]["metadata"]["plan"] = "no_such_plan"

    logged = StringIO.new
    original = Rails.logger
    Rails.logger = ActiveSupport::Logger.new(logged)
    begin
      Shared::StripeBilling.handle(event)
    ensure
      Rails.logger = original
    end

    # Stripe has already been answered true, so nothing will retry: this line
    # is the only trace of a paid subscription without an entitlement, and it
    # must carry every field a replay would need.
    line = logged.string[/\[stripe_billing\] dropped subscription sync: .*/]
    assert_match(/subscription="sub_1"/, line)
    assert_match(/user_id="0"/, line)
    assert_match(/plan="no_such_plan"/, line)
    assert_match(/user_found=false plan_found=false/, line)
  end

  test "a dropped sync keeps its raw object for reconciliation" do
    event = subscription_event("customer.subscription.created", status: "active")
    event["data"]["object"]["metadata"]["user_id"] = "0"

    Shared::StripeBilling.handle(event)
    drop = Shared::BillingSyncDrop.find_by!(stripe_subscription_id: "sub_1")
    assert_equal "user_missing", drop.reason
    assert_equal event["data"]["object"], drop.object
    assert_equal 0, Shared::BillingSubscription.count

    # A later event for the same subscription rewrites the same row.
    event["data"]["object"]["status"] = "canceled"
    Shared::StripeBilling.handle(event)
    assert_equal 1, Shared::BillingSyncDrop.where(stripe_subscription_id: "sub_1").count
    assert_equal "canceled", Shared::BillingSyncDrop.find_by!(stripe_subscription_id: "sub_1").object["status"]
  end

  test "a plan is not offered until its price and both Stripe secrets are configured" do
    plan = Shared::BillingPlan.find("brgen_business_presence")
    with_env("STRIPE_SECRET_KEY" => nil, "STRIPE_WEBHOOK_SECRET" => "whsec_test", plan.price_env => "price_1") do
      refute plan.available?
    end
    with_env("STRIPE_SECRET_KEY" => "sk_live_x", "STRIPE_WEBHOOK_SECRET" => nil, plan.price_env => "price_1") do
      refute plan.available?
    end
    with_env("STRIPE_SECRET_KEY" => "sk_live_x", "STRIPE_WEBHOOK_SECRET" => "whsec_test", plan.price_env => nil) do
      refute plan.available?
    end
    with_env("STRIPE_SECRET_KEY" => "sk_live_x", "STRIPE_WEBHOOK_SECRET" => "whsec_test", plan.price_env => "price_1") do
      assert plan.available?
    end
  end

  test "checkout pins the plan and the caller on the subscription's metadata" do
    plan = Shared::BillingPlan.find("brgen_business_presence")
    with_env("STRIPE_SECRET_KEY" => "sk_live_x", "STRIPE_WEBHOOK_SECRET" => "whsec_test", plan.price_env => "price_1") do
      form = nil
      capture = lambda { |path, body|
        form = body
        { "url" => "https://checkout.stripe.com/c/pay/test" }
      }
      Shared::StripeBilling.stub(:post, capture) do
        url = Shared::StripeBilling.checkout_url(user: @user, plan: plan,
                                                 success_url: "https://brgen.no/billing/ok",
                                                 cancel_url: "https://brgen.no/billing/stop")
        assert_equal "https://checkout.stripe.com/c/pay/test", url
      end
      # The webhook that grants the entitlement reads nothing but the
      # subscription's metadata: a mangled nested form key here would take
      # money and leave the subscriber locked out, which is exactly the class
      # this assertion owns.
      assert_equal "subscription", form["mode"]
      assert_equal "price_1", form["line_items[0][price]"]
      assert_equal "brgen_business_presence", form["subscription_data[metadata][plan]"]
      assert_equal @user.id.to_s, form["subscription_data[metadata][user_id]"]
    end
  end

  def with_env(values)
    previous = values.keys.to_h { |key| [ key, ENV[key] ] }
    values.each { |key, value| value ? ENV[key] = value : ENV.delete(key) }
    yield
  ensure
    previous.each { |key, value| value ? ENV[key] = value : ENV.delete(key) }
  end
end
