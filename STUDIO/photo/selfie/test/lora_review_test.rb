# frozen_string_literal: true

require_relative "../../../repligen/test/minitest_helper"
require "tmpdir"
require "fileutils"
begin
  require_relative "../review"
rescue LoadError => error
  # The library binds libvips at load; a machine without it still runs the rest.
  warn "skipping the review gate tests: #{error.message.lines.first.chomp}"
  return
end

class TestStudioLoraReview < Minitest::Test
  def setup
    @root = Dir.mktmpdir("studio-lora-review-")
    @subject = File.join(@root, "johann")
    FileUtils.mkdir_p(@subject, mode: 0o700)
    File.chmod(0o700, @subject)
    @builder = Studio::Lora::Review::Builder.new(subject: "johann", root: @root)
  end

  def teardown
    FileUtils.remove_entry(@root) if @root && File.directory?(@root)
  end

  # The CLI never passes root, so the default argument is the only path an
  # operator uses. Every other test here supplies root explicitly, which is how
  # an unqualified IdeaPicture constant reached production unnoticed.
  def test_default_root_resolves_to_the_declared_subject_root
    skip "subject tree is absent" unless Dir.exist?(Studio::Visual::IdeaPicture::SUBJECTS)

    builder = Studio::Lora::Review::Builder.new(subject: "johann")
    assert_equal File.expand_path(Studio::Visual::IdeaPicture::SUBJECTS),
                 builder.instance_variable_get(:@root)
  end

  def test_render_inventory_selects_only_final_private_selfie_outputs
    4.times do |index|
      write_private(File.join(@root, "postpro_johann_selfie_#{index + 1}_v1.jpg"))
    end
    write_private(File.join(@root, "postpro_ragnhild_selfie_01_v1.jpg"))
    write_private(File.join(@root, "postpro_johann_film_01_v1.jpg"))
    write_private(File.join(@root, "johann_reference.jpg"))

    paths = @builder.render_files
    assert_equal 4, paths.length
    assert paths.all? { |path| File.basename(path).start_with?("postpro_johann_selfie_") }
  end

  def test_render_inventory_uses_only_the_latest_four_image_series
    old_paths = 6.times.map do |index|
      path = File.join(@root, "postpro_johann_selfie_old_#{index + 1}.jpg")
      write_private(path)
      path
    end
    latest_paths = 4.times.map do |index|
      path = File.join(@root, "postpro_johann_selfie_new_#{index + 1}.jpg")
      write_private(path)
      path
    end
    ledger = File.join(@subject, "ledger.jsonl")
    rows = [
      { "kind" => "series_start", "subject" => "johann", "series_id" => "old", "count" => 6 },
      *old_paths.each_with_index.map { |path, index| { "kind" => "render", "subject" => "johann", "series_id" => "old", "index" => index, "path" => path } },
      { "kind" => "series_start", "subject" => "johann", "series_id" => "new", "count" => 4 },
      *latest_paths.each_with_index.map { |path, index| { "kind" => "render", "subject" => "johann", "series_id" => "new", "index" => index, "path" => path } },
    ]
    File.write(ledger, rows.map { |row| JSON.generate(row) }.join("\n") + "\n", mode: "w", perm: 0o600)
    File.chmod(0o600, ledger)

    assert_equal latest_paths, @builder.render_files
  end

  def test_reference_inventory_uses_only_independent_private_holdout_images
    dataset = File.join(@subject, "dataset")
    evaluation = File.join(@subject, "evaluation")
    [dataset, evaluation].each do |directory|
      FileUtils.mkdir_p(directory, mode: 0o700)
      File.chmod(0o700, directory)
    end
    12.times { |index| write_private(File.join(dataset, "training-#{index}.jpg")) }
    5.times { |index| write_private(File.join(evaluation, "holdout-#{index}.jpg")) }
    File.write(File.join(dataset, "training-0.txt"), "johann_lora", mode: "w", perm: 0o600)

    references = @builder.reference_files
    assert_equal 5, references.length
    assert references.all? { |path| path.include?("/evaluation/") }
    assert_equal (0..4).map { |index| "holdout-#{index}.jpg" }, references.map { |path| File.basename(path) }
  end

  def test_holdout_rejects_a_byte_identical_training_photograph
    dataset = File.join(@subject, "dataset")
    evaluation = File.join(@subject, "evaluation")
    [dataset, evaluation].each do |directory|
      FileUtils.mkdir_p(directory, mode: 0o700)
      File.chmod(0o700, directory)
    end
    12.times { |index| write_private(File.join(dataset, "training-#{index}.jpg")) }
    5.times { |index| write_private(File.join(evaluation, "holdout-#{index}.jpg")) }
    File.write(File.join(evaluation, "duplicate.jpg"), File.read(File.join(dataset, "training-0.jpg")), mode: "w", perm: 0o600)

    error = assert_raises(Studio::Lora::Quality::Error) { @builder.reference_files }
    assert_match(/overlaps the training dataset/, error.message)
  end

  def test_html_review_links_each_reference_and_full_resolution_render
    html = @builder.send(:html_document, html_review_report)

    assert_includes html, "UNAPPROVED_CANDIDATE"
    assert_includes html, "href=\"../../../../evaluation/source.jpg\""
    assert_includes html, "href=\"../../../../candidate.jpg\""
    assert_includes html, "Independent holdout measurements"
    assert_includes html, "Human photographic review"
    assert_includes html, "One clear visual centre"
    assert_includes html, "NOT_REVIEWED"
    assert_includes html, "Generated image measurements"
  end

  def test_review_pixel_diagnostic_rows_show_sample_dimensions_and_exposure_without_a_quality_score
    diagnostics = {
      dimensions: [1536, 2048],
      exposure: {
        mean_luminance: 0.42, p01: 0.03, p99: 0.96,
        clipped_highlights_pct: 0.12, clipped_shadows_pct: 0.08,
      },
      tonal: { histogram_spread: 0.61 },
      contrast: { rms_contrast: 0.27 },
    }
    html = @builder.send(
      :pixel_diagnostic_rows,
      [{ "file" => "portrait.png", "pixel_diagnostics" => diagnostics }]
    )

    assert_includes html, "1536 × 2048"
    assert_includes html, "0.4200"
    assert_includes html, "0.1200%"
    assert_includes html, "0.2700"
  end

  def test_likeness_review_reuses_the_full_training_dataset_validator
    validator = Object.new
    validator.define_singleton_method(:validate_subject) do |subject|
      raise "wrong subject" unless subject == "johann"
      {
        "training_ready" => false,
        "blockers" => [{ "id" => "dataset_image_count", "detail" => "only 4 images" }],
      }
    end

    error = Studio::Lora::Validator.stub(:new, ->(root:) {
      raise "wrong root" unless root == @root
      validator
    }) do
      assert_raises(Studio::Lora::Review::Error) { @builder.send(:require_training_ready!) }
    end

    assert_match(/only 4 images/, error.message)
  end

  def test_likeness_review_continues_only_after_the_full_dataset_gate_passes
    validator = Object.new
    validator.define_singleton_method(:validate_subject) do |_subject|
      { "training_ready" => true, "blockers" => [] }
    end

    Studio::Lora::Validator.stub(:new, ->(root:) { validator }) do
      report = @builder.send(:require_training_ready!)
      assert_equal true, report.fetch("training_ready")
    end
  end

  def test_review_requires_exactly_four_final_renders
    error = assert_raises(Studio::Lora::Review::Error) do
      @builder.validate_render_count!(["one.jpg"])
    end
    assert_match(/expected 4/, error.message)
    assert @builder.validate_render_count!(Array.new(4, "render.jpg"))
  end

  private

  def write_private(path)
    File.write(path, "synthetic image bytes for #{path}", mode: "w", perm: 0o600)
    File.chmod(0o600, path)
  end

  def html_review_report
    {
      "subject" => "johann",
      "model_version" => "owner/johann:modelversion",
      "render_kind" => "UNAPPROVED_CANDIDATE",
      "render_count" => 3,
      "reference_count" => 3,
      "images" => [
        { "role" => "HOLDOUT_REFERENCE", "file" => "source.jpg", "relative_path" => "../../../../evaluation/source.jpg" },
        { "role" => "CANDIDATE", "file" => "candidate.jpg", "relative_path" => "../../../../candidate.jpg" },
      ],
      "reference_measurements" => [],
      "measurements" => [],
      "inference_profile" => "balanced",
      "quality_rubric" => [
        { "criterion" => "identity", "description" => "Same person at full size", "status" => "NOT_REVIEWED" },
        { "criterion" => "composition", "description" => "One clear visual centre", "status" => "NOT_REVIEWED" },
      ],
    }
  end
end
