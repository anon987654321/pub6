# frozen_string_literal: true

require "net/http"
require "json"
require "uri"

module Shared
  # Recurring billing through Stripe: a Checkout Session in subscription mode to
  # start a plan, the customer portal to change or cancel it, and the webhook
  # events that keep Shared::BillingSubscription in step. Stripe holds the card
  # and the invoices; nothing here stores either.
  #
  # A plan is not sellable until both API credentials are present: the secret key
  # starts checkout, while the webhook signing secret is what makes successful
  # payments grant entitlements. Enabling checkout without the latter would take
  # money while leaving the subscriber locked out.
  module StripeBilling
    API = "https://api.stripe.com/v1"
    # The subscription statuses that give access; past_due, unpaid, incomplete
    # and canceled do not.
    ENTITLING_STATUSES = %w[active trialing].freeze
    SUBSCRIPTION_EVENTS = %w[customer.subscription.created customer.subscription.updated
                             customer.subscription.deleted].freeze

    class Error < StandardError; end

    module_function

    def configured?
      ENV["STRIPE_SECRET_KEY"].to_s.strip.present? &&
        ENV["STRIPE_WEBHOOK_SECRET"].to_s.strip.present?
    end

    # Where to send the reader to subscribe to +plan+.
    def checkout_url(user:, plan:, success_url:, cancel_url:)
      customer = user.stripe_customer_id
      payer = customer ? { "customer" => customer } : { "customer_email" => user.email_address }
      subscription_checkout_url(plan:, returns: { success_url:, cancel_url: }, metadata: { user_id: user.id }, payer:)
    end

    # A Checkout Session in subscription mode for +plan+, carrying the plan key
    # and +metadata+ on the subscription, so every later webhook names both.
    # +returns+ holds success_url and cancel_url; +payer+ is the customer or
    # customer_email field, and left empty, Stripe asks.
    def subscription_checkout_url(plan:, returns:, metadata: {}, payer: {})
      raise Error, "#{plan.key} is not available" unless plan.available?

      tags = { plan: plan.key, **metadata }.to_h { |name, value| ["subscription_data[metadata][#{name}]", value.to_s] }
      form = {
        "mode" => "subscription",
        "success_url" => returns.fetch(:success_url), "cancel_url" => returns.fetch(:cancel_url),
        "line_items[0][price]" => plan.price_id, "line_items[0][quantity]" => 1, "allow_promotion_codes" => "true",
      }
      post("/checkout/sessions", form.merge(tags, payer)).fetch("url")
    end

    # A finished Checkout Session with its subscription expanded, read back on
    # the success page to learn what was bought. Raises unless it completed.
    def completed_checkout(session_id)
      session = get("/checkout/sessions/#{session_id}", "expand[]" => "subscription")
      raise Error, "checkout #{session_id} is not complete" unless session["status"] == "complete"

      session
    end

    # Stripe's own page for changing card, plan or cancelling.
    def portal_url(user:, return_url:)
      customer = user.stripe_customer_id or raise Error, "no Stripe customer yet"

      post("/billing_portal/sessions", { "customer" => customer, "return_url" => return_url }).fetch("url")
    end

    # Stops the renewal and keeps what is paid for. The row follows at once
    # rather than waiting for the webhook, which reports the same change.
    def end_with_period!(subscription)
      post("/subscriptions/#{subscription.stripe_subscription_id}", { "cancel_at_period_end" => "true" })
      subscription.update!(cancel_at_period_end: true)
    end

    # Applies a verified webhook event; true when it was a subscription event.
    def handle(event)
      return false unless SUBSCRIPTION_EVENTS.include?(event["type"].to_s)

      sync!(event.dig("data", "object") || {})
      true
    end

    # One row per Stripe subscription, written from what Stripe sent. A replayed
    # or late event rewrites the same row, never a second one.
    def sync!(object)
      metadata = object["metadata"] || {}
      user = ::User.find_by(id: metadata["user_id"])
      plan = Shared::BillingPlan.find(metadata["plan"])
      # handle already answered true, so Stripe will not redeliver: a sync
      # dropped here takes money without granting the entitlement, and silence
      # would leave nothing to reconcile from. Name what was missing, and keep
      # the raw object in Shared::BillingSyncDrop so reconciliation can replay
      # it once the missing side exists; the warn line remains the floor.
      unless user && plan
        reason = [user ? nil : "user", plan ? nil : "plan"].compact.join("_and_") + "_missing"
        Rails.logger.warn(
          "[stripe_billing] dropped subscription sync: subscription=#{object["id"].inspect} " \
          "user_id=#{metadata['user_id'].inspect} plan=#{metadata['plan'].inspect} " \
          "user_found=#{!user.nil?} plan_found=#{!plan.nil?}"
        )
        begin
          drop = Shared::BillingSyncDrop.find_or_initialize_by(stripe_subscription_id: object["id"].to_s)
          drop.update!(reason:, object:)
        rescue StandardError => e
          Rails.logger.warn("[stripe_billing] drop record failed: #{e.class}: #{e.message}")
        end
        return
      end

      row = Shared::BillingSubscription.find_or_initialize_by(stripe_subscription_id: object.fetch("id"))
      # Stripe does not promise order, and it never revives a canceled
      # subscription: an "active" that arrives afterwards is an older event.
      return if row.status == "canceled"

      row.update!(user:, plan_key: metadata["plan"], status: object["status"].to_s,
                  stripe_customer_id: object["customer"], cancel_at_period_end: object["cancel_at_period_end"] == true,
                  current_period_end: period_end(object))
    end

    # Stripe moved current_period_end onto the subscription item in its
    # 2025 API versions; read either.
    def period_end(object)
      seconds = object["current_period_end"] || object.dig("items", "data", 0, "current_period_end")
      Time.zone.at(seconds) if seconds
    end

    # Events identify affected subscriptions. Read current state once per ID
    # because delivery order cannot establish which event still applies.
    def reconciliation_ids(since:)
      query = { "created[gte]" => since.to_i, "types[]" => SUBSCRIPTION_EVENTS, "limit" => 100 }
      ids = {}
      loop do
        page = get("/events", query)
        events = page.fetch("data")
        events.each { |event| ids[event.fetch("data").fetch("object").fetch("id")] = true }
        break unless page.fetch("has_more")

        cursor = events.last&.fetch("id")
        raise Error, "Stripe event cursor stalled" if cursor.nil? || query["starting_after"] == cursor

        query["starting_after"] = cursor
      end
      ids.keys | Shared::BillingSyncDrop.pluck(:stripe_subscription_id)
    end

    def drift(id)
      raise Error, "invalid subscription reference" unless id.match?(/\Asub_[a-zA-Z0-9_]+\z/)

      object = get("/subscriptions/#{id}")
      raise Error, "subscription mismatch" unless object.fetch("id") == id

      row = Shared::BillingSubscription.find_by(stripe_subscription_id: id)
      return [:missing] unless row

      tags = object.fetch("metadata")
      expected = { user_id: tags["user_id"], plan_key: tags["plan"], status: object.fetch("status"),
                   stripe_customer_id: object.fetch("customer"), current_period_end: period_end(object),
                   cancel_at_period_end: object.fetch("cancel_at_period_end") }
      expected.keys.reject { |key| row.public_send(key).to_s == expected[key].to_s }
    end

    def post(path, form)
      request = Net::HTTP::Post.new(URI("#{API}#{path}"))
      request["Content-Type"] = "application/x-www-form-urlencoded"
      request.body = URI.encode_www_form(form)
      send!(request)
    end

    def get(path, query = {})
      uri = URI("#{API}#{path}")
      uri.query = URI.encode_www_form(query) unless query.empty?
      send!(Net::HTTP::Get.new(uri))
    end

    def send!(request)
      uri = request.uri
      request.basic_auth(ENV.fetch("STRIPE_SECRET_KEY"), "")
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 8, read_timeout: 20) do |http|
        http.request(request)
      end
      parse!(response)
    end

    def parse!(response)
      data = JSON.parse(response.body)
      return data if response.is_a?(Net::HTTPSuccess)

      raise Error, "Stripe: #{data.dig("error", "message") || response.code}"
    rescue JSON::ParserError
      raise Error, "Stripe: #{response.code}"
    end
  end
end
