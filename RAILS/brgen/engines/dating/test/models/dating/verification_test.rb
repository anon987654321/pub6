# frozen_string_literal: true

require "test_helper"

class Dating::VerificationTest < ActiveSupport::TestCase
  TEST_PASSWORD = "password123"

  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    @owner = create_user!("verify_owner")
    @reviewer = create_user!("verify_admin")
    @profile = ActsAsTenant.with_tenant(@city) { Dating::Profile.create!(user: @owner, age: 30, visible: false) }
  end

  teardown do
    ActsAsTenant.current_tenant = nil
  end

  test "a request needs a known status, a known pose and a selfie" do
    verification = Dating::Verification.new(profile: @profile, status: "maybe", pose: "wink")

    assert_not verification.valid?
    assert verification.errors.added?(:status, :inclusion, value: "maybe")
    assert verification.errors.added?(:pose, :inclusion, value: "wink")
    assert verification.errors.added?(:selfie, :blank)
  end

  test "every pose drawn for a request is one the model accepts" do
    20.times { assert_includes Dating::Verification::POSES, Dating::Verification.pose_for_request }
  end

  test "a profile may hold only one pending request" do
    request!
    second = build_request

    assert_not second.valid?
    assert second.errors.added?(:base, :already_pending)
  end

  test "a rejected request does not block a new one" do
    request!.reject!(by: @reviewer)

    assert build_request.valid?
  end

  test "approving marks the profile verified and tells its owner" do
    id = request!.id
    found = Dating::Verification.find(id)

    assert_difference "Notification.count", 1 do
      found.approve!(by: @reviewer, note: "")
    end
    found.reload
    assert_equal "verified", found.status
    assert_equal @reviewer.id, found.reviewed_by_id
    assert_not_nil found.reviewed_at
    assert_nil found.review_note
    assert_not_nil @profile.reload.verified_at
    assert_includes Dating::Profile.verified, @profile
  end

  # Photo verification counted for nothing in reputation; it now records a
  # trust signal and recomputes the owner's score.
  test "approving a request records a trust signal and rescores the owner" do
    request!.approve!(by: @reviewer)

    kind = "dating_photo_verified"
    signal = @owner.trust_signals.find_by(kind:)
    assert signal
    assert_equal TrustScore::SIGNAL_WEIGHTS.fetch(kind), signal.weight
    score = @owner.reputation_scores.find_by(scope: "global")
    assert_equal @owner.trust_signals.sum(:weight), score.score
  end

  test "rejecting clears verification but preserves location history" do
    @profile.update_column(:verified_at, Time.current)
    ping = Dating::LocationPing.create!(city: @city, user: @owner, latitude: 60.39, longitude: 5.32,
                                        expires_at: 1.hour.from_now)

    request!.reject!(by: @reviewer, note: "ikke samme person")

    assert_nil @profile.reload.verified_at
    assert_not_includes Dating::Profile.verified, @profile
    assert_equal "ikke samme person", Dating::Verification.last.review_note
    assert Dating::LocationPing.exists?(ping.id), "a photo decision must not erase location history"
    event = Shared::AuditEvent.find_by(action: "dating.verification.rejected", target_type: "Dating::Verification")
    assert event
    assert_equal @reviewer.id, event.actor_id
  end

  test "a rejected verification cannot later be approved" do
    verification = request!
    verification.reject!(by: @reviewer, note: "not a match")
    notification_count = Notification.count

    assert_raises(ActiveRecord::RecordNotFound) { verification.approve!(by: @reviewer) }
    assert_equal "rejected", verification.reload.status
    assert_nil @profile.reload.verified_at
    assert_equal notification_count, Notification.count
  end

  test "a verified request cannot later be rejected" do
    verification = request!
    verification.approve!(by: @reviewer)
    notification_count = Notification.count
    verified_at = @profile.reload.verified_at

    assert_raises(ActiveRecord::RecordNotFound) { verification.reject!(by: @reviewer) }
    assert_equal "verified", verification.reload.status
    assert_equal verified_at, @profile.reload.verified_at
    assert_equal notification_count, Notification.count
  end

  private

  def create_user!(handle)
    User.strict_loading(false).create!(email_address: "#{handle}@brgen.no", password: TEST_PASSWORD, city: @city)
  end

  def build_request
    Dating::Verification.new(profile: @profile, status: "pending",
                             pose: Dating::Verification::POSES.first).tap do |verification|
      attach_pixel!(verification.selfie)
    end
  end

  def request!
    build_request.tap(&:save!)
  end
end
