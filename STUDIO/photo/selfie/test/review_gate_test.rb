# frozen_string_literal: true

require_relative "../../../repligen/test/minitest_helper"
require_relative "../review_gate"
require "fileutils"
require "tmpdir"

class ReviewGateTest < Minitest::Test
  def setup
    @root = Dir.mktmpdir("studio-review-test-")
    File.write(File.join(@root, "SELFIE_one.jpg"), "fixture")
    File.write(File.join(@root, "SELFIE_two.jpg"), "fixture")
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  # The default master is found from this file, so a wrong relative path would
  # surface only on a real review, never in a test that supplies its own.
  def test_the_default_master_entry_point_exists
    master = Studio::Visual::ReviewGate.new(root: @root).instance_variable_get(:@master)
    assert File.file?(master), "#{master} is not a file"
  end

  def test_missing_vision_stays_inconclusive_with_local_observations
    gate = Studio::Visual::ReviewGate.new(root: @root, env: {}, capture: ->(*, **) { flunk "must not call a provider" })
    result = gate.run

    assert_equal "INCONCLUSIVE", result.fetch("status")
    assert_equal "REVIEW_BLOCKED", result.fetch("publication_state")
    assert_includes result.fetch("reason"), "MASTER_VISION_MODEL"
    verdicts = result.fetch("verdicts")
    assert_equal "INCONCLUSIVE", verdicts.fetch("technical")
    assert_equal "INCONCLUSIVE", verdicts.fetch("artistic")
    assert_equal ["gesture", "gaze", "lighting", "optics", "individuality"], verdicts.fetch("vision_required")
    observations = result.fetch("observations")
    assert_equal ["SELFIE_one.jpg", "SELFIE_two.jpg"], observations.keys
    observations.each_value do |entry|
      assert_match(/\A[0-9a-f]{64}\z/, entry.fetch("sha256"))
      assert entry.fetch("unavailable")
    end
    assert File.file?(File.join(@root, result.fetch("receipt")))
  end

  def test_private_subject_material_is_refused_before_any_capture
    private_dir = File.join(@root, "lora", "johann", "sources")
    FileUtils.mkdir_p(private_dir)
    private_path = File.join(private_dir, "source.jpg")
    File.write(private_path, "fixture")

    gate = Studio::Visual::ReviewGate.new(root: @root, env: {}, capture: ->(*, **) { flunk "must not call a provider" })
    result = gate.run(paths: [private_path])

    assert_equal "REVIEW_BLOCKED", result.fetch("status")
    assert_includes result.fetch("reason"), "private subject material"
  end

  def test_external_vision_requires_the_explicit_gate
    env = {
      "MASTER_VISION_MODEL" => "gemini:gemini-2.5-flash",
      "MASTER_COUNCIL_MODELS" => "gemini:one,gemini:two,gemini:three",
      "GEMINI_API_KEY" => "fixture",
    }
    gate = Studio::Visual::ReviewGate.new(root: @root, env: env, capture: ->(*, **) { flunk "must not call a provider" })
    result = gate.run

    assert_equal "INCONCLUSIVE", result.fetch("status")
    assert_equal "REVIEW_BLOCKED", result.fetch("publication_state")
    assert_includes result.fetch("reason"), "MASTER_ALLOW_EXTERNAL_REVIEW=1"
  end

def test_editorial_council_is_recorded_as_a_reviewed_receipt
  env = {
    "MASTER_VISION_MODEL" => "gemini:gemini-2.5-flash",
    "MASTER_COUNCIL_MODELS" => "gemini:one,gemini:two,gemini:three",
    "GEMINI_API_KEY" => "fixture",
    "MASTER_ALLOW_EXTERNAL_REVIEW" => "1",
  }
  status = Struct.new(:ok, :exitstatus) do
    def success? = ok
  end.new(true, 0)
  review = { "status" => "INCONCLUSIVE", "editorial_status" => "RECOMMENDED",
             "shortlist" => ["SELFIE_one.jpg"],
             "selected" => { "selected" => "SELFIE_one.jpg", "reason" => "holds the eye and leaves space" } }
  capture = lambda do |*command, env:|
    if command.first == "ffmpeg"
      File.write(command.last, "png")
      ["", "", status]
    else
      [JSON.generate(review), "", status]
    end
  end
  gate = Studio::Visual::ReviewGate.new(root: @root, env: env, capture: capture)

  result = gate.run

  assert_equal "REVIEWED", result.fetch("status")
  assert_equal "REVIEWED_EDITORIAL", result.fetch("publication_state")
  assert File.file?(File.join(@root, result.fetch("receipt")))
end
def test_a_bare_recommendation_without_a_listed_selection_stays_inconclusive
  [{}, { "shortlist" => ["SELFIE_one.jpg"], "selected" => { "selected" => "SELFIE_two.jpg", "reason" => "x" } },
   { "shortlist" => ["SELFIE_one.jpg"], "selected" => { "selected" => "SELFIE_one.jpg", "reason" => "  " } }].each do |extra|
    env = { "MASTER_VISION_MODEL" => "gemini:gemini-2.5-flash", "MASTER_COUNCIL_MODELS" => "gemini:one,gemini:two,gemini:three",
            "GEMINI_API_KEY" => "fixture", "MASTER_ALLOW_EXTERNAL_REVIEW" => "1" }
    status = Struct.new(:ok, :exitstatus) { def success? = ok }.new(true, 0)
    review = { "status" => "INCONCLUSIVE", "editorial_status" => "RECOMMENDED" }.merge(extra)
    capture = lambda do |*command, env:|
      File.write(command.last, "png") if command.first == "ffmpeg"
      command.first == "ffmpeg" ? ["", "", status] : [JSON.generate(review), "", status]
    end

    result = Studio::Visual::ReviewGate.new(root: @root, env: env, capture: capture).run

    assert_equal "INCONCLUSIVE", result.fetch("status"), extra.inspect
  end
end
end
