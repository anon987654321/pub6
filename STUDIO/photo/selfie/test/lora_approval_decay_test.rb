# frozen_string_literal: true

require_relative "../../../repligen/test/minitest_helper"

begin
  require "date"
  require "digest"
  require "fileutils"
  require "json"
  require "tmpdir"
  require_relative "../quality"
rescue LoadError => error
  warn "skipping approval decay tests: #{error.message}"
  return
end

# A likeness approval is a decision about a face at a point in time. The pure
# state machine is pinned here: no evidence, fresh evidence, old evidence,
# evidence for the wrong profile and an approved version no receipt covers.
class TestStudioLoraApprovalDecay < Minitest::Test
  Quality = Studio::Lora::Quality
  Today = Date.new(2026, 11, 24)

  def decide(approved:, receipt:, profile: "balanced", max_age: 90)
    Quality.approval_state(
      approved_version: approved, receipt: receipt,
      current_profile: profile, max_age_days: max_age, today: Today
    )
  end

  def receipt(version: "owner/model:abc", profile: "balanced", date: Date.new(2026, 11, 20))
    { "model_version" => version, "inference_profile" => profile, "reviewed_at" => date }
  end

  def test_no_approval_and_no_receipt_is_never_reviewed
    assert_equal "NEVER_REVIEWED", decide(approved: nil, receipt: nil)
  end

  def test_fresh_receipt_on_the_active_profile_is_current
    assert_equal "CURRENT", decide(approved: "owner/model:abc", receipt: receipt)
  end

  def test_old_receipt_is_stale_by_age
    old = receipt(date: Date.new(2026, 8, 1))
    assert_equal "STALE_AGE", decide(approved: "owner/model:abc", receipt: old)
  end

  def test_receipt_on_a_retired_profile_is_stale_by_profile
    drifted = receipt(profile: "identity")
    assert_equal "STALE_PROFILE", decide(approved: "owner/model:abc", receipt: drifted)
  end

  def test_approved_version_without_a_matching_receipt_is_unreviewed
    other = receipt(version: "owner/model:zzz")
    assert_equal "UNREVIEWED_VERSION", decide(approved: "owner/model:abc", receipt: other)
    assert_equal "UNREVIEWED_VERSION", decide(approved: "owner/model:abc", receipt: nil)
  end

  def test_future_dated_receipt_cannot_authorize_generation
    future = receipt(date: Today + 1)
    assert_equal "UNREVIEWED_VERSION", decide(approved: "owner/model:abc", receipt: future)
  end

  def test_age_boundary_is_inclusive_of_the_max_age
    boundary = receipt(date: Today - 90)
    assert_equal "CURRENT", decide(approved: "owner/model:abc", receipt: boundary)
    assert_equal "STALE_AGE", decide(approved: "owner/model:abc", receipt: receipt(date: Today - 91))
  end

# review.rb names its folder with a T between date and time
# (20261224T193703808776). The approval matcher once accepted digits only, so
# no review it wrote could ever be approved.
def test_a_review_folder_stamped_with_a_t_can_be_approved
  Dir.mktmpdir("studio-approval-") do |root|
    subject = File.join(root, "probe"); stamp = "20261224T193703808776"
    directory = File.join(subject, ".cache", "likeness-review", stamp)
    FileUtils.mkdir_p(directory, mode: 0o700)
    [subject, File.join(subject, ".cache"), File.dirname(directory), directory].each { File.chmod(0o700, _1) }
    images = Array.new(5) { { "role" => "HOLDOUT_REFERENCE" } } + Array.new(3) { { "role" => "CANDIDATE" } }
    path = File.join(directory, "review.json")
    File.write(path, JSON.generate("schema" => "studio.lora.review.v1", "subject" => "probe", "model_version" => "owner/model:abc",
      "inference_profile" => "balanced", "consent_valid" => true, "review_consent_valid" => true,
      "evaluation_set" => { "disjoint_from_training" => true }, "images" => images), perm: 0o600)
    receipt = Quality.send(:approval_receipt, subject, Digest::SHA256.file(path).hexdigest)
    refute_nil receipt, "the T-stamped review was not found"
    assert_equal "owner/model:abc", receipt["model_version"]
    assert_equal Date.new(2026, 12, 24), receipt["reviewed_at"]
  end
end
end
