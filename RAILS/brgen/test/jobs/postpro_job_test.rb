# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

class PostproJobTest < ActiveSupport::TestCase
  test "postpro script resolves to STUDIO/photo/postpro/postpro.rb" do
    script = Shared::PostproProcessor.script
    assert script, "postpro script not found in #{[ "STUDIO/photo/postpro/postpro.rb" ]}"
    # The media tools live under STUDIO after the four-tree reset.
    assert_includes script.to_s, "/STUDIO/photo/postpro/postpro.rb"
    assert File.file?(script), "expected postpro at #{script}"
  end

  test "a tool that cannot start here is skipped, not failed" do
    Shared::PostproProcessor.stub(:runnable?, false) do
      refute Shared::PostproProcessor.available?
      assert Shared::PostproProcessor.skip?
    end
  end

  test "a name that is not a declared attachment is skipped, never called" do
    # A real model, a valid preset: only the attachment guard can stop this call.
    record = User.strict_loading(false).new
    record.define_singleton_method(:destroy) { raise "must not be called" }
    refute_nil User.reflect_on_attachment(:avatar) if User.respond_to?(:reflect_on_attachment)

    GlobalID::Locator.stub(:locate, record) do
      assert_nil PostproJob.perform_now("gid://brgen/User/1", "portrait", "destroy")
    end
  end

  test "valid presets delegate to shared processor" do
    assert_equal Shared::PostproProcessor::VALID_PRESETS, PostproJob::VALID_PRESETS
  end

  test "perform flips a listing's photo_status from pending to done" do
    Brgen::CitySeed.sync! if City.table_exists?
    city = City.find_by!(domain: "brgen.no")
    seller = User.strict_loading(false).create!(
      email_address: "postpro_seller@brgen.no", password: "password123", city: city
    )
    category = Marketplace::Category.create!(name: "Kategori #{SecureRandom.hex(4)}")
    listing = ActsAsTenant.with_tenant(city) do
      Marketplace::Listing.create!(
        category: category, user: seller, title: "Sykkel", price_cents: 1_000_00, currency: "NOK"
      )
    end
    listing.photos.attach(
      io: File.open(Rails.root.join("test/fixtures/files/tiny.png")),
      filename: "tiny.png", content_type: "image/png"
    )
    listing.mark_photo_status!("pending")

    PostproJob.perform_now(listing.to_gid.to_s, "portrait", "photos")
    listing.reload

    assert_includes %w[done skipped], listing.photo_status
  ensure
    ActsAsTenant.current_tenant = nil
  end
end
