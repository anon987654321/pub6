# frozen_string_literal: true

require_relative "../../repligen/test/minitest_helper"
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

  def test_missing_provider_blocks_and_writes_a_receipt
    gate = Studio::Visual::ReviewGate.new(root: @root, env: {}, capture: ->(*, **) { flunk "must not call a provider" })
    result = gate.run

    assert_equal "REVIEW_BLOCKED", result.fetch("status")
    assert_includes result.fetch("reason"), "MASTER_VISION_MODEL"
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

    assert_equal "REVIEW_BLOCKED", result.fetch("status")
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
  capture = lambda do |*command, env:|
    if command.first == "ffmpeg"
      File.write(command.last, "png")
      ["", "", status]
    else
      [JSON.generate({ "status" => "INCONCLUSIVE", "editorial_status" => "RECOMMENDED" }), "", status]
    end
  end
  gate = Studio::Visual::ReviewGate.new(root: @root, env: env, capture: capture)

  result = gate.run

  assert_equal "REVIEWED", result.fetch("status")
  assert_equal "REVIEWED_EDITORIAL", result.fetch("publication_state")
  assert File.file?(File.join(@root, result.fetch("receipt")))
end
end
