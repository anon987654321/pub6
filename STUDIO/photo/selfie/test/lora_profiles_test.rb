# frozen_string_literal: true

require_relative "../../../repligen/test/minitest_helper"
require "tmpdir"
require "fileutils"
require "yaml"
require_relative "../validate"

class TestStudioLoraValidator < Minitest::Test
  def test_private_mode_restoration_refuses_links_before_changing_any_entry
    require_relative "../migrate_local"
    migration = Studio::Lora::LocalMigration
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      subject, marker, outside, link = write_linked_mode_fixture(root)
      assert_raises(migration::Error) { migration.restore_private_modes!(root:) }
      assert_equal 0o644, File.stat(outside).mode & 0o777
      assert_equal 0o644, File.stat(marker).mode & 0o777
      File.unlink(link)
      File.symlink(outside, link)
      assert_raises(migration::Error) { migration.restore_private_modes!(root:) }
      File.unlink(link)
      assert_equal ["fixture"], migration.restore_private_modes!(root:)
      assert_equal 0o700, File.stat(subject).mode & 0o777
      assert_equal 0o600, File.stat(marker).mode & 0o777
      assert_equal 0o644, File.stat(outside).mode & 0o777
      assert_raises(migration::Error) { migration.restore_private_modes!(root:, env: { "MASTER_PRODUCTION" => "1" }) }
    end
  end

  def test_repository_profiles_are_discovered_without_provider_calls
    # Git preserves executable bits, not privacy modes: a fresh checkout leaves
    # the committed private descriptors at 644, which the validator must treat
    # as a violation. Establish the documented precondition explicitly (the
    # same owner-only restoration `rake secure` performs) before validating.
    require_relative "../migrate_local"
    Studio::Lora::LocalMigration.restore_private_modes!
    report = Studio::Lora::Validator.new.validate_all
    names = report.fetch("subjects").map { |item| item.fetch("subject") }

    %w[johann merethe ragnhild].each { |name| assert_includes names, name }
    assert_equal 0, report.fetch("provider_calls")
    assert_equal true, report.fetch("read_only")
    assert report.fetch("subjects").all? { |item| item.fetch("state") == "PASS" }
  end

  def test_a_subject_without_a_descriptor_is_blocked_not_ready
    # The privacy gate the old pin tried to assert: readiness requires the
    # operator's private descriptor. The committed subjects ship theirs and
    # `rake secure` restores owner-only modes, so they legitimately validate
    # as ready; the gate itself is proven on a checkout-fresh subject tree,
    # which by design ships no subject.env (see Validator.validate_subject).
    Dir.mktmpdir do |root|
      # A directory with a subject marker but no descriptor: discovered as a
      # subject, then blocked exactly as the public-checkout design promises.
      FileUtils.mkdir_p(File.join(root, "unconfigured"))
      File.write(File.join(root, "unconfigured", "train.yaml"), "--- {}\n")
      report = Studio::Lora::Validator.new(root: root).validate_all
      subject = report.fetch("subjects").fetch(0)
      assert_equal "unconfigured", subject.fetch("subject")
      assert_equal "PASS", subject.fetch("state")
      refute subject.fetch("training_ready")
      assert_equal "BLOCKED", subject.fetch("training_readiness")
      assert subject.fetch("blockers").any? { |blocker| blocker.fetch("id") == "subject_descriptor" }
    end
  end

  def test_dataset_size_floor_and_ceiling_come_from_the_shared_standard
    standard = YAML.safe_load_file(File.join(Studio::Lora::Validator::ROOT, "config", "training_standards.yml"))
    assert_equal standard.fetch("quality").fetch("min_images"), Studio::Lora::Validator::MINIMUM_IMAGES
    assert_equal standard.fetch("quality").fetch("max_images"), Studio::Lora::Validator::MAXIMUM_IMAGES
  end

  def test_committed_subject_plans_share_one_fast_flux_training_standard
    standard = YAML.safe_load_file(File.join(Studio::Lora::Validator::ROOT, "config", "training_standards.yml"))
    %w[johann ragnhild merethe].each do |subject|
      plan = YAML.safe_load_file(File.join(Studio::Lora::Validator::SUBJECTS, subject, "train.yaml"))
      assert_equal 1, plan.fetch("schema"), "#{subject} schema"
      assert_equal subject, plan.fetch("subject")
      assert_equal standard.fetch("dataset").fetch("path"), plan.fetch("dataset").fetch("path")
      assert_equal standard.fetch("dataset").fetch("caption_ext"), plan.fetch("dataset").fetch("caption_ext")
      assert_equal "REPLICATE_DESTINATION", plan.fetch("destination_env")
      assert_equal subject, plan.fetch("model_directory")
    end
    assert_equal "replicate/fast-flux-trainer", standard.fetch("replicate").fetch("trainer")
    assert_equal "subject", standard.fetch("replicate").fetch("lora_type")
    assert_equal 1000, standard.fetch("replicate").fetch("training_steps")
  end

  def test_plan_cannot_drift_from_the_fast_flux_trainer_contract
    with_subject do |root, directory|
      write_descriptor(directory)
      dataset = File.join(directory, "dataset")
      write_dataset(dataset, 12)
      write_training_plan(directory, dataset: "dataset")
      path = File.join(directory, "train.yaml")
      plan = YAML.safe_load_file(path)
      plan["dataset"]["caption_ext"] = "md"
      File.write(path, YAML.dump(plan))
      write_valid_consent(directory)

      report = Studio::Lora::Validator.new(root:).validate_subject("sample")
      assert_equal "FAIL", report.fetch("state")
      assert_includes report.fetch("blockers").map { |item| item["id"] }, "dataset_caption_contract"
    end
  end

  def test_complete_private_training_plan_is_ready_for_operator_review
    with_subject do |root, directory|
      write_descriptor(directory)
      dataset = File.join(directory, "dataset")
      FileUtils.mkdir_p(dataset)
      write_dataset(dataset, 12)
      write_training_plan(directory, dataset: "dataset")
      write_valid_consent(directory)

      report = Studio::Lora::Validator.new(root:).validate_subject("sample")

      assert_equal "PASS", report.fetch("state")
      assert_equal true, report.fetch("training_ready")
      assert_equal "READY_FOR_OPERATOR_REVIEW", report.fetch("training_readiness")
      assert report.fetch("checks").any? { |item| item["id"] == "dataset_integrity" }
    end
  end

  def test_dataset_captions_must_contain_the_exact_subject_trigger
    with_subject do |root, directory|
      write_descriptor(directory)
      dataset = File.join(directory, "dataset")
      write_dataset(dataset, 12, first_caption: "NOTSAMPLE portrait")
      write_training_plan(directory, dataset: "dataset")
      write_valid_consent(directory)

      report = Studio::Lora::Validator.new(root:).validate_subject("sample")

      assert_equal "PASS", report.fetch("state")
      refute report.fetch("training_ready")
      assert_includes report.fetch("blockers").map { |item| item["id"] }, "dataset_caption_trigger"
    end
  end

  def test_oversized_caption_is_blocked_before_its_contents_are_read
    with_subject do |root, directory|
      write_descriptor(directory)
      dataset = File.join(directory, "dataset")
      write_dataset(dataset, 12, first_caption: "SAMPLE " + ("portrait " * 2_000))
      write_training_plan(directory, dataset: "dataset")
      write_valid_consent(directory)

      report = Studio::Lora::Validator.new(root:).validate_subject("sample")

      refute report.fetch("training_ready")
      assert_includes report.fetch("blockers").map { |item| item["id"] }, "dataset_caption_size"
    end
  end

  def test_blank_dataset_path_is_blocked_not_misreported_as_ready
    with_subject do |root, directory|
      write_descriptor(directory)
      write_training_plan(directory, dataset: "")

      report = Studio::Lora::Validator.new(root:).validate_subject("sample")

      assert_equal "FAIL", report.fetch("state")
      refute report.fetch("training_ready")
      assert_includes report.fetch("blockers").map { |item| item["id"] }, "dataset_path_contract"
    end
  end

  def test_training_manifest_lookup_refuses_symlinked_weights
    outside = Dir.mktmpdir("lora-outside-")
    begin
      with_subject do |root, directory|
        write_descriptor(directory)
        FileUtils.mkdir_p(File.join(outside, "sample"))
        File.write(File.join(outside, "sample", "replicate_training.json"),
                   JSON.generate("version" => "owner/model:" + ("a" * 64)))
        File.symlink(outside, File.join(directory, "weights"))
        write_training_plan(directory, dataset: "")

        report = Studio::Lora::Validator.new(root:).validate_subject("sample")

        assert_equal "FAIL", report.fetch("state")
        assert_includes report.fetch("blockers").map { |item| item["id"] }, "replicate_manifest_path"
      end
    ensure
      FileUtils.remove_entry(outside) if File.directory?(outside)
    end
  end

  def test_private_training_manifest_requires_owner_only_directories_and_file
    with_subject do |root, directory|
      write_descriptor(directory)
      dataset = File.join(directory, "dataset")
      write_dataset(dataset, 12)
      write_training_plan(directory, dataset: "dataset")
      write_valid_consent(directory)

      weights = File.join(directory, "weights")
      model_directory = File.join(weights, "sample")
      FileUtils.mkdir_p(model_directory, mode: 0o700)
      [weights, model_directory].each { |path| File.chmod(0o700, path) }
      manifest = File.join(model_directory, "replicate_training.json")
      File.write(manifest, JSON.generate("version" => "owner/model:" + ("a" * 64)), mode: "w", perm: 0o600)
      File.chmod(0o600, manifest)
      assert_manifest_permissions_block_validation(root, [
        [weights, 0o755, 0o700],
        [model_directory, 0o755, 0o700],
        [manifest, 0o644, 0o600],
      ])
    end
  end

  def test_dataset_cannot_escape_the_private_subject_directory
    with_subject do |root, directory|
      write_descriptor(directory)
      File.symlink("../shared-dataset", File.join(directory, "dataset"))
      write_training_plan(directory, dataset: "dataset")

      report = Studio::Lora::Validator.new(root:).validate_subject("sample")

      assert_equal "FAIL", report.fetch("state")
      assert_includes report.fetch("blockers").map { |item| item["id"] }, "dataset_path"
    end
  end

  def test_trigger_must_match_and_automatic_publication_must_be_disabled
    with_subject do |root, directory|
      write_descriptor(directory)
      write_training_plan(directory, dataset: "", trigger: "OTHER")

      report = Studio::Lora::Validator.new(root:).validate_subject("sample")
      blocker_ids = report.fetch("blockers").map { |item| item["id"] }

      assert_equal "FAIL", report.fetch("state")
      assert_includes blocker_ids, "trainer_trigger_matches_subject"
      assert_includes blocker_ids, "dataset_path_contract"
    end
  end

  def test_symlinked_private_subject_descriptor_is_not_replaced_by_the_example
    with_subject do |root, directory|
      descriptor = File.join(directory, "subject.env")
      File.symlink("missing.env", descriptor)
      File.write(File.join(directory, "subject.env.example"), "TRIGGER=SAMPLE\n", mode: "w", perm: 0o644)

      report = Studio::Lora::Validator.new(root:).validate_subject("sample")

      assert_equal "FAIL", report.fetch("state")
      assert_includes report.fetch("blockers").map { |item| item["id"] }, "subject_descriptor_path"
    end
  end

  def test_private_subject_descriptor_must_be_owner_only
    with_subject do |root, directory|
      write_descriptor(directory)
      File.chmod(0o644, File.join(directory, "subject.env"))

      report = Studio::Lora::Validator.new(root:).validate_subject("sample")

      assert_equal "FAIL", report.fetch("state")
      refute report.fetch("training_ready")
      assert_includes report.fetch("blockers").map { |item| item["id"] }, "subject_descriptor_permissions"
    end
  end

  def test_subject_descriptor_rejects_secret_fields_and_duplicate_keys
    with_subject do |root, directory|
      File.write(File.join(directory, "subject.env"), <<~ENV)
        TRIGGER=SAMPLE
        TRIGGER=OTHER
        MODEL=sample
        DESCRIPTOR=ordinary portrait subject
        REPLICATE_API_TOKEN=must-not-live-here
      ENV
      File.chmod(0o600, File.join(directory, "subject.env"))
      write_training_plan(directory, dataset: "")

      report = Studio::Lora::Validator.new(root:).validate_subject("sample")
      blocker_ids = report.fetch("blockers").map { |item| item["id"] }

      assert_equal "FAIL", report.fetch("state")
      assert_includes blocker_ids, "duplicate_subject_field"
      assert_includes blocker_ids, "credential_in_subject_descriptor"
    end
  end

  private

  def with_subject
    Dir.mktmpdir("studio-lora-validator-") do |root|
      directory = File.join(root, "sample")
      FileUtils.mkdir_p(directory, mode: 0o700)
      File.chmod(0o700, directory)
      yield root, directory
    end
  end

  def write_valid_consent(directory)
    evidence = File.join(directory, "evidence")
    FileUtils.mkdir_p(evidence, mode: 0o700)
    File.chmod(0o700, evidence)
    subject_file = File.join(evidence, "subject-consent.txt")
    source_file = File.join(evidence, "dataset-rights.txt")
    File.write(subject_file, "synthetic subject authority\n", mode: "w", perm: 0o600)
    File.write(source_file, "synthetic dataset authority\n", mode: "w", perm: 0o600)
    File.chmod(0o600, subject_file)
    File.chmod(0o600, source_file)
    path = File.join(directory, "consent.yml")
    File.write(path, YAML.dump(consent_record), mode: "w", perm: 0o600)
    File.chmod(0o600, path)
  end

  def consent_record
    {
      "schema" => 1,
      "subject" => "sample",
      "subject_consent" => subject_consent_evidence,
      "source_rights" => source_rights_evidence
    }
  end

  def subject_consent_evidence
    {
      "likeness_generation" => true, "provider_processing" => true,
      "model_training" => true, "model_retention" => true,
      "evidence" => {
        "granted_by" => "synthetic test authority",
        "granted_on" => "2026-11-14",
        "covers" => %w[likeness_generation provider_processing model_training model_retention],
        "stored_at" => "evidence/subject-consent.txt",
      }
    }
  end

  def source_rights_evidence
    {
      "generation_use" => true, "provider_processing" => true, "training_use" => true,
      "evidence" => {
        "training_dataset" => {
          "granted_by" => "synthetic dataset authority",
          "granted_on" => "2026-11-14",
          "covers" => %w[generation_use provider_processing training_use],
          "stored_at" => "evidence/dataset-rights.txt",
        },
      }
    }
  end

  def write_linked_mode_fixture(root)
    subject = File.join(root, "fixture")
    FileUtils.mkdir_p(subject, mode: 0o755)
    marker = File.join(subject, "train.yaml")
    outside = File.join(root, "outside")
    File.write(marker, "schema: 1")
    File.write(outside, "unchanged")
    File.chmod(0o644, marker)
    File.chmod(0o644, outside)
    link = File.join(subject, "link")
    File.link(outside, link)
    [subject, marker, outside, link]
  end

  def assert_manifest_permissions_block_validation(root, paths)
    paths.each do |path, insecure_mode, secure_mode|
      File.chmod(insecure_mode, path)
      report = Studio::Lora::Validator.new(root:).validate_subject("sample")

      assert_equal "FAIL", report.fetch("state")
      refute report.fetch("training_ready")
      assert_includes report.fetch("blockers").map { |item| item["id"] }, "replicate_manifest_permissions"
      File.chmod(secure_mode, path)
    end
  end

  def write_dataset(directory, count, first_caption: nil)
    FileUtils.mkdir_p(directory, mode: 0o700)
    File.chmod(0o700, directory)
    count.times do |index|
      image = File.join(directory, "photo-#{index}.jpg")
      File.write(image, "image", mode: "w", perm: 0o600)
      caption = index.zero? && first_caption ? first_caption : "SAMPLE portrait #{index}"
      caption_path = File.join(directory, "photo-#{index}.txt")
      File.write(caption_path, caption, mode: "w", perm: 0o600)
      File.chmod(0o600, image)
      File.chmod(0o600, caption_path)
    end
  end

  def write_descriptor(directory)
    File.write(File.join(directory, "subject.env"), <<~ENV)
      TRIGGER=SAMPLE
      MODEL=sample
      REPLICATE_DESTINATION=owner/sample-private
      REPLICATE_MODEL=
      DESCRIPTOR=ordinary portrait subject
    ENV
    File.chmod(0o600, File.join(directory, "subject.env"))
  end

  def write_training_plan(directory, dataset:, trigger: "SAMPLE", push_to_hub: false)
    File.write(File.join(directory, "train.yaml"), YAML.dump({
      "schema" => 1,
      "subject" => "sample",
      "trigger_word" => trigger,
      "dataset" => { "path" => dataset, "caption_ext" => "txt" },
      "destination_env" => "REPLICATE_DESTINATION",
      "model_directory" => "sample",
      "legacy_publication_flag" => push_to_hub,
    }))
  end
end
