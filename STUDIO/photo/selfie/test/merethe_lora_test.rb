# frozen_string_literal: true

require "tmpdir"
require "fileutils"
require "stringio"
require_relative "../../../repligen/test/minitest_helper"
require_relative "../lora/merethe/prepare"

# Dataset mechanics use a synthetic authorization record; the actual consent
# gate is exercised by lora_consent_test.rb.

class TestMeretheLoraPackage < Minitest::Test
  include SyntheticSubjectConsent

  def test_merethe_lora_uses_the_canonical_subject_root
    assert_equal File.expand_path("../../selfie/lora/merethe", __dir__), Studio::MeretheLora::SUBJECT_ROOT
  end

  # The former home is STUDIO/repligen/lora/merethe; a path one level short
  # (STUDIO/photo/repligen) would make the migration a silent no-op.
  def test_the_legacy_root_is_the_former_repligen_folder
    studio = File.expand_path("../../..", __dir__)
    assert_equal File.join(studio, "repligen/lora/merethe"), Studio::MeretheLora::LEGACY_SUBJECT_ROOT
    assert File.directory?(File.dirname(File.dirname(Studio::MeretheLora::LEGACY_SUBJECT_ROOT))), "STUDIO/repligen must exist"
  end

  def test_legacy_migration_carries_private_consent_evidence_with_its_record
    assert_includes Studio::MeretheLora::LEGACY_DATA_ENTRIES, "consent.yml"
    assert_includes Studio::MeretheLora::LEGACY_DATA_ENTRIES, "evidence"
  end

  def test_historical_source_inventory_is_complete_and_pinned
    assert_equal 15, Studio::MeretheLora::SOURCE_FILES.size
    assert_equal "8e1955ae130592ab7c20ee266c024f061431c67e", Studio::MeretheLora::SOURCE_COMMIT
    assert Studio::MeretheLora::SOURCE_FILES.values.all? { |sha| sha.match?(/\A[0-9a-f]{40}\z/) }
  end

  def test_only_face_led_candidates_enter_the_initial_identity_set
    assert_equal %w[10.jpg 11.jpg 12.jpg 13.jpg], Studio::MeretheLora::CURATED_CAPTIONS.keys
    assert Studio::MeretheLora::CURATED_CAPTIONS.values.all? { |caption| caption.include?("MERETHE") }
  end

  def test_public_caption_templates_do_not_publish_personal_appearance_details
    captions = Studio::MeretheLora::CURATED_CAPTIONS.values.join(" ").downcase

    assert captions.include?("merethe")
    refute_match(/ash-blonde|blue eyes|hair|adult woman/, captions)
  end

  def test_preflight_minimum_matches_trainer_floor_and_target_range
    assert_equal 12, Studio::MeretheLora::MIN_IMAGES
    assert_equal [12, 18], [Studio::MeretheLora::TARGET_MIN_IMAGES, Studio::MeretheLora::MAX_IMAGES]
  end

  def test_trainer_and_recipe_match_the_shared_fast_flux_standard
    standard = YAML.safe_load_file(File.expand_path("../../selfie/config/training_standards.yml", __dir__))
    replicate = standard.fetch("replicate")
    assert_equal replicate.fetch("trainer"), Studio::MeretheLora::TRAINER
    assert_equal replicate.fetch("version"), Studio::MeretheLora::TRAINER_VERSION
    assert_equal 1000, replicate.fetch("training_steps")
    assert_equal "subject", replicate.fetch("lora_type")
    assert_equal 42, replicate.fetch("seed")
  end

  def test_prepared_dataset_and_zip_are_published_while_previous_pair_is_archived
    Dir.mktmpdir("merethe-publish-") do |root|
      dataset_path, zip_path, staging_root, staged_dataset, staged_zip, archive_parent =
        stage_prepared_artifact_pair(root)

      result = Studio::MeretheLora.publish_prepared_artifacts!(
        staged_dataset:, staged_zip:, staging_root:, dataset_path:, zip_path:,
        archive_root_parent: archive_parent
      )

      assert_equal "new dataset", File.read(File.join(dataset_path, "new.txt"))
      assert_equal "new zip", File.read(zip_path)
      assert_equal 0o700, File.stat(dataset_path).mode & 0o777
      assert_equal 0o600, File.stat(zip_path).mode & 0o777

      archive_root = result.fetch("archive_root")
      archived_dataset = result.fetch("archived").fetch("dataset")
      archived_zip = result.fetch("archived").fetch("zip")
      assert_equal archive_root, File.dirname(archived_dataset)
      assert_equal archive_root, File.dirname(archived_zip)
      assert_equal "previous dataset", File.read(File.join(archived_dataset, "old.txt"))
      assert_equal "previous zip", File.read(archived_zip)
    end
  end

  def test_failed_pair_publication_keeps_previous_archive_new_dataset_and_staged_zip
    Dir.mktmpdir("merethe-rollback-") do |root|
      dataset_path, zip_path, staging_root, staged_dataset, staged_zip, archive_parent =
        stage_prepared_artifact_pair(root)
      original_rename = File.method(:rename)
      failing_rename = lambda do |source, target|
        raise Errno::EACCES, staged_zip if source == staged_zip

        original_rename.call(source, target)
      end

      error = nil
      File.stub(:rename, failing_rename) do
        error = assert_raises(Studio::MeretheLora::Error) do
          Studio::MeretheLora.publish_prepared_artifacts!(
            staged_dataset:, staged_zip:, staging_root:, dataset_path:, zip_path:,
            archive_root_parent: archive_parent
          )
        end
      end

      archive_root = error.message[/archive=([^;]+)/, 1]
      assert File.directory?(archive_root)
      assert_equal "previous dataset", File.read(File.join(archive_root, "dataset", "old.txt"))
      assert_equal "previous zip", File.read(File.join(archive_root, "merethe_training.zip"))
      assert_equal "new dataset", File.read(File.join(dataset_path, "new.txt"))
      assert_equal "new zip", File.read(staged_zip)
      assert_match(/no prepared assets were deleted/, error.message)
    end
  end

  def stage_prepared_artifact_pair(root)
    dataset_path = File.join(root, "dataset")
    zip_path = File.join(root, "training.zip")
    staging_root = File.join(root, "stage")
    staged_dataset = File.join(staging_root, "dataset")
    staged_zip = File.join(staging_root, "training.zip")
    FileUtils.mkdir_p(dataset_path)
    File.write(File.join(dataset_path, "old.txt"), "previous dataset")
    File.write(zip_path, "previous zip")
    FileUtils.mkdir_p(staged_dataset)
    File.write(File.join(staged_dataset, "new.txt"), "new dataset")
    File.write(staged_zip, "new zip")
    archive_parent = File.join(root, "archives")
    FileUtils.mkdir_p(archive_parent, mode: 0o700)
    [dataset_path, zip_path, staging_root, staged_dataset, staged_zip, archive_parent]
  end

  def test_recovery_cli_does_not_prepare_or_replace_a_dataset
    output = StringIO.new
    error_output = StringIO.new
    recovered = { "status" => "RECOVERED", "source_count" => 15 }

    Studio::MeretheLora.stub(:recover!, recovered) do
      Studio::MeretheLora.stub(:prepare!, -> { flunk "recovery must not prepare a dataset" }) do
        status = Studio::MeretheLora.run_cli(["--recover"], output:, error_output:)
        assert_equal 0, status
      end
    end

    assert_includes output.string, '"status": "RECOVERED"'
    assert_empty error_output.string
  end

  def test_preparation_is_local_only
    source = File.read(File.expand_path("../../selfie/lora/merethe/prepare.rb", __dir__))
    refute_match(/train_lora|upload_zip|REPLICATE_API_TOKEN/, source)
  end
end
