# frozen_string_literal: true

require "test_helper"

# Upholding a report takes the reported thing off every public page, and
# reversing the decision puts it back.
class ReportedContentTakedownTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    ActsAsTenant.current_tenant = City.find_by!(domain: "brgen.no")
    @seller = create_user("rct_seller")
    @reader = create_user("rct_reader")
    @moderator = create_user("rct_mod")
    category = Marketplace::Category.create!(name: "Ur", slug: "ur-#{SecureRandom.hex(4)}")
    @store = Marketplace::Store.create!(owner: @seller, name: "Urbutikken", slug: "ur-#{SecureRandom.hex(4)}")
    @listing = Marketplace::Listing.create!(user: @seller, category:, title: "Falsk klokke", price_cents: 1_000, stock: 5)
  end

  teardown { ActsAsTenant.current_tenant = nil }

  def create_user(name)
    User.strict_loading(false).create!(
      email_address: "#{name}@brgen.no", password: "password123", username: name, guest: false
    )
  end

  def report(target) = ModerationWorkflow.report!(reporter: @reader, target:, reason: "scam")

  def decide(report, status)
    ModerationWorkflow.transition!(report: ModerationReport.find(report.id), status:, actor: @moderator)
  end

  def assert_taken_down_and_restored(target, scope)
    complaint = report(target)
    assert scope.call.exists?(target.id)
    decide(complaint, "resolved")
    assert_not scope.call.exists?(target.id), "#{target.class} is still public"
    decide(complaint, "dismissed")
    assert scope.call.exists?(target.id), "#{target.class} did not come back"
  end

  def bought_order
    order = @listing.orders.create!(buyer: @reader, price_cents: 1_000, quantity: 1)
    order.mark_paid!(reference: "test")
    order
  end

  test "a listing, a shop, a question and a story come down and go back up" do
    story = Story.new(user: @seller, caption: "Salg")
    attach_pixel!(story.media, filename: "story.png")
    story.save!
    question = @listing.questions.create!(user: @reader, body: "Ekte?")

    assert_taken_down_and_restored(@listing, -> { Marketplace::Listing.publicly_visible })
    assert_taken_down_and_restored(@store, -> { Marketplace::Store.publicly_visible })
    assert_taken_down_and_restored(question, -> { Marketplace::Question.for_display })
    assert_taken_down_and_restored(story, -> { Story.alive })
  end

  test "a seller cannot put a removed listing back or sell from it" do
    decide(report(@listing), "resolved")
    Marketplace::Listing.find(@listing.id).update!(status: "active")
    removed = Marketplace::Listing.strict_loading(false).find(@listing.id)

    assert_not_predicate removed, :buyable?
    assert_not Marketplace::ListingPolicy.new(@reader, removed).show?
    assert_not Marketplace::Listing.publicly_visible.exists?(removed.id)
  end

  test "a shop takes its listings down with it, and a casual listing stays" do
    stocked = Marketplace::Listing.create!(user: @seller, category: @listing.category, store: @store,
                                           title: "Klokke i butikk", price_cents: 1_000, stock: 5)
    order = stocked.orders.create!(buyer: @reader, price_cents: 1_000, quantity: 1, status: "accepted")
    complaint = report(@store)
    startable = -> { Marketplace::Order.strict_loading(false).find(order.id).startable? }
    assert startable.call

    decide(complaint, "resolved")
    assert_equal [ @listing.id ], Marketplace::Listing.publicly_visible.where(id: [ stocked.id, @listing.id ]).ids
    assert_not Marketplace::ListingPolicy.new(@reader, Marketplace::Listing.find(stocked.id)).show?
    assert_not startable.call

    decide(complaint, "dismissed")
    assert Marketplace::Listing.publicly_visible.exists?(stocked.id)
    assert startable.call
  end

  test "a paying buyer is offered the review, and a removed review leaves the rating" do
    bought_order
    listing = Marketplace::Listing.strict_loading(false).find(@listing.id)
    assert listing.reviewable_by?(@reader)

    review = listing.reviews.create!(user: @reader, rating: 1, body: "Svindel")
    assert_equal [ 1, 1 ], Marketplace::Listing.where(id: listing.id).pick(:rating, :reviews_count).map(&:to_i)
    decide(report(review), "resolved")
    assert_equal 0, Marketplace::SellerPerformance.new(@seller).summary[:review_count]
    assert_equal [ 0, 0 ], Marketplace::Listing.where(id: listing.id).pick(:rating, :reviews_count).map(&:to_i)
  end

  test "a report outlives what it was about" do
    question = @listing.questions.create!(user: @reader, body: "Ekte?")
    complaint = report(question)
    question.destroy!

    decide(complaint, "resolved")
    assert_equal "resolved", complaint.reload.status
  end

  test "every report control reaches the moderators" do
    host! "brgen.no"
    post session_path, params: { email_address: @reader.email_address, password: "password123" }

    [ @store, @listing.questions.create!(user: @seller, body: "Ekte?") ].each do |target|
      assert_difference(-> { ModerationReport.count }, 1) do
        post reports_path, params: { target_gid: target.to_signed_global_id.to_s, reason: "scam" }
      end
    end
  end
end
