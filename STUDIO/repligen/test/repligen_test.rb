# frozen_string_literal: true

require "fileutils"
require "tmpdir"
require_relative "minitest_helper"
require_relative "../chain"

# A provider stand-in for the typed graph: it records what was uploaded and
# asked, and copies a real fixture into place so local steps have something to
# operate on.
class GraphClient
  attr_reader :predictions, :uploads

  def initialize(source)
    @source = source
    @predictions = []
    @uploads = []
  end

  def upload_media(path, subject:)
    @uploads << path
    "https://files.example/#{File.basename(path)}?subject=#{subject}"
  end

  def predict(model, input, timeout: nil)
    @predictions << { "model" => model, "input" => input, "timeout" => timeout }
    { "output" => "https://delivery.example/#{@predictions.length}.png" }
  end

  def download_url(_url, path)
    FileUtils.cp(@source, path)
  end
end

class TestStudioReplicateRepligen < Minitest::Test
  include FfmpegAvailable

  def setup
    skip "ffmpeg is not on PATH" unless ffmpeg?

    @dir = Dir.mktmpdir
    @frame = File.join(@dir, "frame.png")
    assert system("ffmpeg", "-y", "-loglevel", "error", "-f", "lavfi",
                  "-i", "testsrc=size=64x64:rate=1:duration=1", "-frames:v", "1", @frame)
    @client = GraphClient.new(@frame)
  end

  def teardown
    FileUtils.remove_entry(@dir) if File.directory?(@dir)
  end

  def test_plan_rejects_a_forward_reference
    definition = [
      { "id" => "a", "model" => "google/nano-banana", "inputs" => { "image" => "$b" } },
      { "id" => "b", "model" => "google/nano-banana", "inputs" => {} }
    ]
    error = assert_raises(ArgumentError) { Studio::ReplicateClient::Chain.plan(definition: definition) }
    assert_match(/before it is produced/, error.message)
  end

  def test_plan_marks_local_steps_free_and_resolves_backwards
    plan = Studio::ReplicateClient::Chain.plan(definition: "spectacle")
    assert_equal 12, plan.length
    assert_equal 0.0, plan.find { |step| step["id"] == "degrade" }["estimated_cost_usd"]
    assert_equal 0.0, plan.find { |step| step["id"] == "assemble" }["estimated_cost_usd"]
    assert_equal %w[heal score], plan.find { |step| step["id"] == "assemble" }["references"]
  end

  def test_a_plan_prices_a_clip_as_the_spend_guard_does
    inputs = { "duration" => 6, "resolution" => "480P" }
    plan = Studio::ReplicateClient::Chain.plan(
      definition: [{ "id" => "clip", "model" => "minimax/h3-lite", "produces" => "video", "inputs" => inputs }]
    )
    assert_equal Studio::ReplicateClient::Models.video_cost_usd("minimax/h3-lite", inputs),
                 plan.first.fetch("estimated_cost_usd")
  end

  def test_a_budget_refuses_unpriced_steps_before_anything_is_spent
    spent = []
    budget = Object.new
    budget.define_singleton_method(:consume!) { |amount| spent << amount }
    definition = [{ "id" => "portrait", "model" => "google/nano-banana", "inputs" => { "prompt" => "x" } }]
    error = assert_raises(ArgumentError) do
      Studio::ReplicateClient::Chain.run_graph(
        client: Object.new, source: @frame, definition:, subject: "probe", directory: @dir, budget:
      )
    end
    assert_match(/no catalogue price: portrait/, error.message)
    assert_empty spent
  end

  def test_graph_resolves_refs_uploads_and_runs_local_degrade
    definition = [
      { "id" => "portrait", "model" => "google/nano-banana", "produces" => "image",
        "inputs" => { "prompt" => "x", "image_input" => ["$source"] } },
      { "id" => "degrade", "local" => "degrade", "produces" => "image",
        "inputs" => { "media" => "$portrait", "mode" => "pixelate", "intensity" => 0.5 } }
    ]
    result = Studio::ReplicateClient::Chain.run_graph(
      client: @client, source: @frame, definition: definition, subject: "probe", directory: @dir
    )

    assert_equal 1, @client.predictions.length
    assert_equal 1, @client.uploads.length
    assert_equal "x", @client.predictions.first.fetch("input").fetch("prompt")
    assert_equal 1, @client.predictions.first.fetch("input").fetch("image_input").length
    assert File.file?(result.fetch("path"))
    assert_equal 0o600, File.stat(result.fetch("path")).mode & 0o777
    assert_equal "degrade_pixelate.png", File.basename(result.fetch("path"))
  end

  def test_assemble_muxes_video_and_audio
    video = File.join(@dir, "v.mp4")
    audio = File.join(@dir, "a.mp3")
    assert system("ffmpeg", "-y", "-loglevel", "error", "-f", "lavfi",
                  "-i", "testsrc=size=64x64:rate=5:duration=1", "-pix_fmt", "yuv420p", video)
    assert system("ffmpeg", "-y", "-loglevel", "error", "-f", "lavfi",
                  "-i", "sine=frequency=440:duration=1", audio)

    definition = [
      { "id" => "assemble", "local" => "assemble", "produces" => "file",
        "inputs" => { "video" => video, "audio" => audio, "out" => "out.mp4" } }
    ]
    result = Studio::ReplicateClient::Chain.run_graph(
      client: @client, source: @frame, definition: definition, subject: "probe", directory: @dir
    )

    assert File.file?(result.fetch("path"))
    assert_equal 0o600, File.stat(result.fetch("path")).mode & 0o777
  end
end
