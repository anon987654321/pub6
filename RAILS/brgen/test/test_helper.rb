# frozen_string_literal: true

# Coverage starts before Rails boots so application, engine and view execution cannot disappear behind load-time blind spots.
require_relative "../../__shared/test/coverage"

ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require "minitest/mock"

# Host admission refuses a recognized domain without its city row, so every
# request-scoped test needs the catalogue in the test database. Sync once at
# boot, before parallel workers fork, with the same guard and idempotent
# upsert the seeds use; per-test `City.find_by(...) || City.create!` fallbacks
# keep working unchanged.
Brgen::CitySeed.sync! if defined?(Brgen::CitySeed) && ActiveRecord::Base.connection.table_exists?(:cities)

# Parallel workers do not inherit the forked parent's rows: each worker gets a
# database cloned from the schema alone, so the boot-time sync above never
# reaches them and host admission answers 503 for every recognized host. The
# catalogue is idempotent, so re-syncing it in every worker costs one upsert
# pass and restores what the boot sync intended.
ActiveSupport::TestCase.parallelize_setup do |_worker|
  Brgen::CitySeed.sync! if defined?(Brgen::CitySeed) && ActiveRecord::Base.connection.table_exists?(:cities)
end

require "shared/test_defaults"

module ActiveSupport
  class TestCase
    Shared::TestDefaults.install!(self)

    # 1x1 transparent PNG. Several models refuse to be valid without an
    # attachment — a dating profile may not be visible without a photo, and a
    # story may not exist without media — so building one is setup, not the
    # subject of any single test. Two test files had already written this
    # constant out for themselves.
    PIXEL_PNG = Base64.decode64(
      "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="
    )

    def attach_pixel!(attachment, filename: "pixel.png")
      attachment.attach(io: StringIO.new(PIXEL_PNG), filename: filename, content_type: "image/png")
    end

    # Takeaway refuses an empty order at create — has_line_items and
    # meets_minimum_order both run on: :create — so an order has to be built
    # with its line items rather than filled in afterwards. Five test files
    # created bare orders and added items on the next line, which is the shape
    # the validation exists to reject.
    def build_takeaway_order(restaurant:, user:, item: nil, quantity: 1, **attrs)
      item ||= Takeaway::MenuItem.create!(
        restaurant: restaurant, name: "Dagens rett",
        price_cents: [ restaurant.min_order_cents.to_i, 12_000 ].max, available: true
      )
      order = Takeaway::Order.new(
        { user: user, restaurant: restaurant, delivery_address: "Torget 1" }.merge(attrs)
      )
      order.order_items.build(menu_item: item, quantity: quantity, unit_price_cents: item.price_cents)
      order
    end

    def place_takeaway_order!(**kwargs)
      build_takeaway_order(**kwargs).tap(&:save!)
    end
  end
end

# Signing in inside an integration test means writing the same signed
# session_id cookie the app writes. Two integration files had their own copy;
# if the signing changes, both must change, so one module owns it.
module SessionCookieSignIn
  def sign_in_with_session_cookie!(user)
    session = user.sessions.create!(user_agent: "test", ip_address: "127.0.0.1")
    secret = Rails.application.key_generator.generate_key("signed cookie")
    verifier = ActiveSupport::MessageVerifier.new(
      secret,
      digest: "SHA1",
      serializer: ActiveSupport::MessageEncryptor::NullSerializer
    )
    cookies[:session_id] = verifier.generate(session.id.to_s)
  end
end

# Two brgen model tests need a user in the test city. The city is a test setup
# detail, so the builder lives here rather than in either file.
module CityUserBuilder
  def user(prefix)
    User.strict_loading(false).create!(
      email_address: "#{prefix}-#{SecureRandom.hex(4)}@brgen.no",
      password: "password123",
      city: @city,
    )
  end
end
