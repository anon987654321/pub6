# frozen_string_literal: true

require "fileutils"
require "open3"
require "tmpdir"
require "yaml"
require_relative "../../../repligen/test/minitest_helper"
require_relative "../consent"

class TestLoraConsent < Minitest::Test
  Consent = Studio::Lora::Consent
  REPOSITORY_ROOT = File.expand_path("../../../..", __dir__)

  def setup
    @root = Dir.mktmpdir("studio-lora-consent-")
    @subject_dir = File.join(@root, "probe")
  end

  def teardown
    FileUtils.remove_entry(@root) if @root && File.directory?(@root)
  end

  def test_missing_private_consent_blocks_without_creating_a_record
    FileUtils.mkdir_p(@subject_dir, mode: 0o700)
    error = assert_raises(Consent::Error) do
      Consent.require!(subject: "probe", subject_directory: @subject_dir)
    end
    assert_match(/private consent.yml is missing/, error.message)
    refute File.exist?(File.join(@subject_dir, "consent.yml"))
  end

  def test_generation_requires_written_subject_consent_and_source_rights
    write_record
    report = Consent.validate(subject: "probe", subject_directory: @subject_dir, action: :generation)
    assert report.fetch("valid"), report.fetch("errors").join("; ")
  end

  def test_training_requires_separate_training_and_retention_permissions
    write_record
    report = Consent.validate(subject: "probe", subject_directory: @subject_dir, action: :training)
    refute report.fetch("valid")
    assert report.fetch("errors").any? { |error| error.include?("model_training") }
    assert report.fetch("errors").any? { |error| error.include?("model_retention") }

    write_record(training: true)
    report = Consent.validate(subject: "probe", subject_directory: @subject_dir, action: :training)
    assert report.fetch("valid"), report.fetch("errors").join("; ")
  end

  def test_likeness_review_always_requires_an_evaluation_source_record
    write_record
    assert_equal ["evaluation_photographs"],
                 Consent.required_source_sets(subject: "probe", subject_directory: @subject_dir, action: :likeness_review)
    report = Consent.validate(
      subject: "probe", subject_directory: @subject_dir, action: :likeness_review
    )
    refute report.fetch("valid")
    assert report.fetch("errors").any? { |error| error.include?("evaluation_photographs") }
  end

  def test_local_likeness_review_requires_its_own_subject_and_source_permissions
    write_record(review: true)
    report = Consent.validate(
      subject: "probe", subject_directory: @subject_dir, action: :likeness_review
    )
    assert report.fetch("valid"), report.fetch("errors").join("; ")
    assert_equal ["evaluation_photographs"],
                 Consent.required_source_sets(subject: "probe", subject_directory: @subject_dir, action: :likeness_review)
  end

  def test_publication_and_distribution_are_separate_permissions
    write_record(training: true)
    refute Consent.validate(subject: "probe", subject_directory: @subject_dir, action: :publication).fetch("valid")
    refute Consent.validate(subject: "probe", subject_directory: @subject_dir, action: :distribution).fetch("valid")

    write_record(training: true, publication: true, distribution: true)
    assert Consent.validate(subject: "probe", subject_directory: @subject_dir, action: :publication).fetch("valid")
    assert Consent.validate(subject: "probe", subject_directory: @subject_dir, action: :distribution).fetch("valid")
  end

  def test_an_unreadably_large_or_shapeless_record_is_never_permission
    { "#" * (Consent::MAX_RECORD_BYTES + 1) => "exceeds", "- a list\n" => "must be a mapping" }.each do |body, reason|
      write_record(training: true)
      path = File.join(@subject_dir, "consent.yml")
      File.write(path, body)
      File.chmod(0o600, path)
      report = Consent.validate(subject: "probe", subject_directory: @subject_dir, action: :training)

      refute report.fetch("valid")
      assert_includes report.fetch("errors").join("; "), reason
    end
  end

  def test_public_or_symlinked_evidence_is_refused
    write_record
    path = File.join(@subject_dir, "evidence", "source-rights.txt")
    File.chmod(0o644, path)
    report = Consent.validate(subject: "probe", subject_directory: @subject_dir)
    refute report.fetch("valid")
    assert report.fetch("errors").any? { |error| error.include?("stored_at") }

    File.chmod(0o600, path)
    File.delete(path)
    outside = File.join(@root, "outside.txt")
    File.write(outside, "outside evidence", mode: "w", perm: 0o600)
    File.symlink(outside, path)
    refute Consent.validate(subject: "probe", subject_directory: @subject_dir).fetch("valid")
  end

  def test_subject_media_and_permission_records_are_ignored_for_new_files
    paths = %w[
      STUDIO/photo/selfie/lora/probe/sources/photo.jpg
      STUDIO/photo/selfie/lora/probe/source.jpg
      STUDIO/photo/selfie/lora/probe/checkpoint.safetensors
      STUDIO/photo/selfie/lora/probe/references/reference.jpg
      STUDIO/photo/selfie/lora/probe/subject.env
      STUDIO/photo/selfie/lora/probe/consent.yml
      STUDIO/photo/selfie/lora/probe/evidence/permission.pdf
      STUDIO/photo/selfie/lora/probe/weights/adapter.safetensors
      STUDIO/photo/selfie/lora/probe/out/render.jpg
      STUDIO/photo/selfie/lora/probe/retouched/photo.jpg
      STUDIO/photo/selfie/lora/probe/dataset/photo.jpg
      STUDIO/photo/selfie/lora/probe/dataset_first/photo.jpg
      STUDIO/photo/selfie/lora/probe/ledger.jsonl
    ]
    output, error, status = Open3.capture3(
      "git", "check-ignore", "--no-index", "--stdin",
      chdir: REPOSITORY_ROOT, stdin_data: "#{paths.join("\n")}\n"
    )

    assert status.success?, "git check-ignore failed: #{error}"
    assert_equal paths.sort, output.lines.map(&:strip).sort,
                 "new subject material must stay local by default"
  end

  def test_source_photographs_must_be_private_and_singly_linked
    write_record
    references = File.join(@subject_dir, "references")
    FileUtils.mkdir_p(references, mode: 0o700)
    File.chmod(0o700, references)
    image = File.join(references, "portrait.jpg")
    File.write(image, "synthetic reference", mode: "w", perm: 0o644)
    File.chmod(0o644, image)

    error = assert_raises(Consent::Error) do
      Consent.required_source_sets(subject: "probe", subject_directory: @subject_dir)
    end
    assert_match(/owner-only \(0600\)/, error.message)

    File.chmod(0o600, image)
    assert_equal %w[reference_photographs subject_sources],
                 Consent.required_source_sets(subject: "probe", subject_directory: @subject_dir)

    linked = File.join(references, "second-name.jpg")
    File.link(image, linked)
    error = assert_raises(Consent::Error) do
      Consent.required_source_sets(subject: "probe", subject_directory: @subject_dir)
    end
    assert_match(/singly-linked/, error.message)
  end

  def test_nested_source_files_are_scanned_and_kept_private
    write_record
    archive = File.join(@subject_dir, "sources", "archive")
    FileUtils.mkdir_p(archive, mode: 0o700)
    File.chmod(0o700, archive)
    image = File.join(archive, "old-portrait.jpg")
    File.write(image, "synthetic nested source", mode: "w", perm: 0o644)
    File.chmod(0o644, image)

    error = assert_raises(Consent::Error) do
      Consent.required_source_sets(subject: "probe", subject_directory: @subject_dir)
    end
    assert_match(/owner-only \(0600\)/, error.message)

    File.chmod(0o600, image)
    assert_equal %w[subject_sources],
                 Consent.required_source_sets(subject: "probe", subject_directory: @subject_dir)
  end

  def test_merethe_archive_and_additional_photos_are_distinct_source_sets
    sources = File.join(@subject_dir, "sources")
    additional = File.join(sources, "additional")
    FileUtils.mkdir_p(additional, mode: 0o700)
    File.chmod(0o700, sources)
    File.chmod(0o700, additional)
    File.write(File.join(sources, "01.jpg"), "archive fixture", mode: "w", perm: 0o600)
    File.write(File.join(additional, "portrait.jpg"), "additional fixture", mode: "w", perm: 0o600)
    assert_equal %w[me2_archive additional_images],
                 Consent.required_source_sets(subject: "merethe", subject_directory: @subject_dir)
  end

  private

  def write_record(training: false, publication: false, distribution: false, review: false)
    evidence = prepare_consent_fixtures(@subject_dir, training:, review:)
    write_consent_evidence_files(evidence, review:)
    subject_scopes, source_scopes = consent_scopes(
      training:, publication:, distribution:, review:
    )
    subject_permissions, source_permissions = consent_permission_flags(
      training:, publication:, distribution:, review:
    )
    document = consent_document(
      subject_scopes, source_scopes, subject_permissions, source_permissions,
      training:, review:
    )
    path = File.join(@subject_dir, "consent.yml")
    File.write(path, YAML.dump(document), mode: "w", perm: 0o600)
    File.chmod(0o600, path)
  end

  def prepare_consent_fixtures(subject_dir, training:, review:)
    FileUtils.mkdir_p(subject_dir, mode: 0o700)
    evidence = File.join(subject_dir, "evidence")
    FileUtils.mkdir_p(evidence, mode: 0o700)
    File.chmod(0o700, evidence)
    sources = File.join(subject_dir, "sources")
    FileUtils.mkdir_p(sources, mode: 0o700)
    File.write(File.join(sources, "photo.jpg"), "synthetic source image", mode: "w", perm: 0o600)
    if training
      dataset = File.join(subject_dir, "dataset")
      FileUtils.mkdir_p(dataset, mode: 0o700)
      File.chmod(0o700, dataset)
      File.write(File.join(dataset, "training.jpg"), "synthetic training image", mode: "w", perm: 0o600)
    end
    if review
      evaluation = File.join(subject_dir, "evaluation")
      FileUtils.mkdir_p(evaluation, mode: 0o700)
      File.chmod(0o700, evaluation)
      File.write(File.join(evaluation, "holdout.jpg"), "synthetic holdout image", mode: "w", perm: 0o600)
    end
    evidence
  end

  def write_consent_evidence_files(evidence, review:)
    subject_file = File.join(evidence, "subject-consent.txt")
    source_file = File.join(evidence, "source-rights.txt")
    dataset_file = File.join(evidence, "dataset-rights.txt")
    evaluation_file = File.join(evidence, "evaluation-rights.txt")
    File.write(subject_file, "synthetic subject authority\n", mode: "w", perm: 0o600)
    File.write(source_file, "synthetic source authority\n", mode: "w", perm: 0o600)
    File.write(dataset_file, "synthetic dataset authority\n", mode: "w", perm: 0o600)
    File.write(evaluation_file, "synthetic evaluation authority\n", mode: "w", perm: 0o600) if review
    File.chmod(0o600, subject_file)
    File.chmod(0o600, source_file)
    File.chmod(0o600, dataset_file)
  end

  def consent_scopes(training:, publication:, distribution:, review:)
    subject_scopes = %w[likeness_generation provider_processing]
    source_scopes = %w[generation_use provider_processing]
    subject_scopes << "likeness_review" if review
    if training
      subject_scopes += %w[model_training model_retention]
      source_scopes << "training_use"
    end
    if publication
      subject_scopes << "model_publication"
      source_scopes << "model_publication"
    end
    if distribution
      subject_scopes << "model_distribution"
      source_scopes << "model_distribution"
    end
    [subject_scopes, source_scopes]
  end

  def consent_permission_flags(training:, publication:, distribution:, review:)
    subject_permissions = {
      "likeness_generation" => true, "provider_processing" => true,
      "likeness_review" => review,
      "model_training" => training, "model_retention" => training,
      "model_publication" => publication, "model_distribution" => distribution
    }
    source_permissions = {
      "generation_use" => true, "provider_processing" => true, "training_use" => training,
      "review_use" => review,
      "model_publication" => publication, "model_distribution" => distribution
    }
    [subject_permissions, source_permissions]
  end

  def consent_document(subject_scopes, source_scopes, subject_permissions, source_permissions,
                       training:, review:)
    {
      "schema" => 1,
      "subject" => "probe",
      "subject_consent" => subject_permissions.merge(
        "evidence" => {
          "granted_by" => "synthetic test authority",
          "granted_on" => "2026-11-14",
          "covers" => subject_scopes,
          "stored_at" => "evidence/subject-consent.txt",
        }
      ),
      "source_rights" => source_permissions.merge(
        "evidence" => {
          "subject_sources" => {
            "granted_by" => "synthetic source-rights authority",
            "granted_on" => "2026-11-14",
            "covers" => source_scopes.dup,
            "stored_at" => "evidence/source-rights.txt",
          },
          **conditional_source_evidence(source_scopes, training:, review:)
        }
      )
    }
  end

  def conditional_source_evidence(source_scopes, training:, review:)
    {
      **(training ? {
        "training_dataset" => {
          "granted_by" => "synthetic dataset authority",
          "granted_on" => "2026-11-14",
          "covers" => source_scopes.dup,
          "stored_at" => "evidence/dataset-rights.txt",
        },
      } : {}),
      **(review ? {
        "evaluation_photographs" => {
          "granted_by" => "synthetic evaluation authority",
          "granted_on" => "2026-11-14",
          "covers" => ["review_use"],
          "stored_at" => "evidence/evaluation-rights.txt",
        },
      } : {}),
    }
  end
end
