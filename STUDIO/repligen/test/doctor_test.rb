# frozen_string_literal: true

require_relative "minitest_helper"
require "tmpdir"
require "fileutils"
require_relative "../doctor"

class TestStudioDoctor < Minitest::Test
  def test_root_layout_reports_an_output_limit_as_uninspectable
    Studio::Subprocess.stub(:capture3, ->(*arguments, **_) {
      raise Studio::Subprocess::OutputLimitError, "stdout exceeded 64 bytes: git"
    }) do
      valid, detail = Studio::Doctor.root_layout
      refute valid
      assert_equal "Cannot inspect STUDIO root: Studio::Subprocess::OutputLimitError", detail
    end
  end

  def test_catalogue_reports_local_age_and_promotion_transition
    Dir.mktmpdir do |root|
      doctor = catalogue_doctor_with_promotional_pricing(root)
      assert_promotion_window_pricing(doctor)
      assert_pricing_transitions_after_promotion_expires(doctor)
    end
  end

  def catalogue_doctor_with_promotional_pricing(root)
    FileUtils.mkdir_p(File.join(root, "repligen"))
    File.write(File.join(root, "repligen", "models.yml"), <<~YAML)
      verified_on: "2026-11-24"
      default_engine: example/image
      text_to_image:
        example/image: {}
      image_to_video:
        example/video:
          pricing:
            promotion_until: "2026-12-31"
        example/unpriced: {}
      YAML
    Studio::Doctor.new(root:)
  end

  def assert_promotion_window_pricing(doctor)
    checks = []
    doctor.send(:catalogue_check, checks, today: Date.new(2026, 12, 31))
    assert_equal %w[models_catalogue video_pricing_window], checks.map { |check| check.fetch("id") }
    assert_includes checks.first.fetch("detail"), "37 days ago"
    assert_includes checks.first.fetch("detail"), "live catalogue not checked"
    assert_includes checks.last.fetch("detail"), "promotional pricing"
    refute_includes checks.last.fetch("detail"), "example/unpriced"
    assert Studio::Doctor.ready?(checks)
  end

  def assert_pricing_transitions_after_promotion_expires(doctor)
    checks = []
    doctor.send(:catalogue_check, checks, today: Date.new(2027, 1, 1))
    assert_includes checks.last.fetch("detail"), "list pricing"
    assert Studio::Doctor.ready?(checks)

    checks.clear
    doctor.send(:catalogue_check, checks, today: Date.new(2026, 11, 23))
    assert_equal "FAIL", checks.first.fetch("state")
    refute Studio::Doctor.ready?(checks)
  end

  def test_missing_or_malformed_catalogue_is_not_ready
    Dir.mktmpdir do |root|
      doctor = Studio::Doctor.new(root:)
      checks = []
      doctor.send(:catalogue_check, checks)
      assert_equal "FAIL", checks.first.fetch("state")
      FileUtils.mkdir_p(File.join(root, "repligen"))
      File.write(File.join(root, "repligen", "models.yml"), "- invalid")
      checks.clear
      doctor.send(:catalogue_check, checks)
      assert_equal "FAIL", checks.first.fetch("state")
    end
  end

  def test_only_fail_and_blocked_states_make_a_report_not_ready
    refute Studio::Doctor.ready?([{ "state" => "BLOCKED" }])
    refute Studio::Doctor.ready?([{ "state" => "FAIL" }])
    assert Studio::Doctor.ready?([{ "state" => "PASS" }, { "state" => "OPTIONAL_MISSING" }])
    refute Studio::Doctor.ready?([{ "state" => "INCONCLUSIVE" }])
  end

  def test_studio_root_contains_exactly_the_four_declared_owners
    Dir.mktmpdir do |root|
      assert system("git", "-C", root, "init", "-q")
      Studio::Doctor::ROOT_OWNERS.each do |owner|
        FileUtils.mkdir_p(File.join(root, owner))
        File.write(File.join(root, owner, "README.md"), owner)
      end
      File.write(File.join(root, "README.md"), "README.md")
      assert system("git", "-C", root, "add", "--force", "--", ".")
      File.write(File.join(root, ".DS_Store"), "local only")
      valid, detail = Studio::Doctor.root_layout(root)
      assert valid, detail
      File.write(File.join(root, "stray.txt"), "no")
      assert Studio::Doctor.root_layout(root).first, "untracked local files are not source owners"
      assert system("git", "-C", root, "add", "--", "stray.txt")
      valid, detail = Studio::Doctor.root_layout(root)
      refute valid
      assert_includes detail, "stray.txt"
    end
  end

  def test_root_layout_refuses_symlinked_standalone_file
    Dir.mktmpdir do |root|
      assert system("git", "-C", root, "init", "-q")
      Studio::Doctor::ROOT_OWNERS.each do |owner|
        FileUtils.mkdir_p(File.join(root, owner))
        File.write(File.join(root, owner, "README.md"), owner)
      end
      File.symlink("dilla/README.md", File.join(root, "README.md"))
      assert system("git", "-C", root, "add", "--force", "--", ".")
      valid, detail = Studio::Doctor.root_layout(root)
      refute valid
      assert_includes detail, "README.md"
    end
  end

  def test_root_layout_without_git_evidence_is_not_ready
    Dir.mktmpdir { |root| refute Studio::Doctor.root_layout(root).first }
  end

  def test_report_is_explicitly_read_only_and_never_calls_a_provider
    report = Studio::Doctor.new.report

    assert_equal "studio.doctor.v1", report.fetch("schema")
    assert_equal true, report.fetch("read_only")
    assert_equal 0, report.fetch("provider_calls")
    assert report.fetch("checks").all? { |check| check.keys.sort == %w[detail id state] }
  end

  def test_missing_provider_credential_is_inconclusive_and_not_ready
    checks = []
    doctor = Studio::Doctor.new

    Studio::ReplicateClient.stub(:load_token, "") do
      doctor.send(:provider_credential_check, checks, paths: [])
    end

    check = checks.fetch(0)
    assert_equal "provider_credentials", check.fetch("id")
    assert_equal "INCONCLUSIVE", check.fetch("state")
    refute Studio::Doctor.ready?(checks)
    refute_includes check.fetch("detail"), "token"
  end

  def test_world_readable_provider_token_file_fails_closed
    Dir.mktmpdir do |directory|
      token_path = File.join(directory, "config.json")
      File.write(token_path, '{"api_token":"not-a-real-token"}')
      File.chmod(0o644, token_path)
      checks = []

      Studio::ReplicateClient.stub(:load_token, "") do
        Studio::Doctor.new.send(:provider_credential_check, checks, paths: [token_path])
      end

      check = checks.fetch(0)
      assert_equal "provider_credentials", check.fetch("id")
      assert_equal "FAIL", check.fetch("state")
      refute_includes check.fetch("detail"), token_path
      refute Studio::Doctor.ready?(checks)
    end
  end

  def test_private_index_and_history_findings_hide_subject_names_and_paths
    history = "STUDIO/photo/selfie/lora/merethe/sources/01.jpg\nSTUDIO/photo/selfie/lora/ragnhild/subject.env\n"
    checks = run_private_media_check_with_stubbed_git(history)

    index_check = checks.find { |check| check.fetch("id") == "private_subject_index" }
    history_check = checks.find { |check| check.fetch("id") == "private_subject_history" }
    assert_equal "PASS", index_check.fetch("state")
    assert_equal "BLOCKED", history_check.fetch("state")
    assert_includes history_check.fetch("detail"), "2 subject-private path(s)"

    serialized = JSON.generate(checks)
    refute_includes serialized, "merethe"
    refute_includes serialized, "ragnhild"
    refute_includes serialized, "sources/01.jpg"
    refute_includes serialized, "subject.env"
  end

  def run_private_media_check_with_stubbed_git(history)
    doctor = Studio::Doctor.new
    checks = []
    status = Struct.new(:success?).new(true)

    Studio::Subprocess.stub(:capture3, ->(*arguments, timeout:) {
      if arguments.include?("ls-files")
        assert_equal 10, timeout
        ["", "", status]
      elsif arguments.include?("rev-parse")
        assert_equal 10, timeout
        ["false", "", status]
      else
        assert_includes arguments, "--all"
        assert_includes arguments, ":(glob)STUDIO/photo/selfie/lora/*/sources/**"
        assert_equal 45, timeout
        [history, "", status]
      end
    }) do
      doctor.send(:private_media_check, checks)
    end
    checks
  end

  def test_loose_subject_photographs_are_private_even_outside_sources
    doctor = Studio::Doctor.new

    assert doctor.send(:private_path?, "STUDIO/photo/selfie/lora/johann/portrait.jpg")
    assert doctor.send(:private_path?, "STUDIO/photo/selfie/lora/ragnhild/contact-sheet.png")
    assert doctor.send(:private_path?, "STUDIO/photo/selfie/lora/merethe/model.safetensors")
    refute doctor.send(:private_path?, "STUDIO/photo/selfie/lora/ragnhild/train.yaml")
    assert_includes Studio::Doctor::PRIVATE_PATHSPECS, ":(glob)STUDIO/photo/selfie/**/*.jpg"
  end

  # Finished renders sit in a per-subject folder beside the tools. A forced add
  # must count as private, and the tools folders must not.
  def test_finished_renders_of_a_subject_count_as_private
    doctor = Studio::Doctor.new

    assert doctor.send(:private_path?, "STUDIO/photo/ragnhild/ragnhild_cafe.jpg")
    assert doctor.send(:private_path?, "STUDIO/photo/wenche/film.mp4")
    refute doctor.send(:private_path?, "STUDIO/photo/postpro/postpro.rb")
    refute doctor.send(:private_path?, "STUDIO/photo/selfie/likeness_series.rb")
    assert_includes Studio::Doctor::PRIVATE_PATHSPECS, ":(glob)STUDIO/photo/ragnhild/**"
  end

  # The staging tree is the one place recovered subject material waits before
  # installation. Its own .gitignore keeps it out of the index; a forced add
  # must still be counted here, and in the history scan.
  def test_staged_subject_material_counts_as_private
    doctor = Studio::Doctor.new

    assert doctor.send(:private_path?, "STUDIO/__TMP_SOURCE/johann/sources/johann-20260725-015451.jpg")
    assert doctor.send(:private_path?, "STUDIO/__TMP_SOURCE/ragnhild/consent.yml")
    assert doctor.send(:private_path?,
                       "STUDIO/__TMP_SOURCE/ragnhild/weights/ragnhild_legacy_sdxl/ragnhild_legacy.safetensors")
    assert_includes Studio::Doctor::PRIVATE_PATHSPECS, ":(glob)STUDIO/__TMP_SOURCE/**"

    history = "STUDIO/__TMP_SOURCE/wenche/sources/wenche-outdoor-wide.jpg\n"
    checks = run_private_media_check_with_stubbed_git(history)
    history_check = checks.find { |check| check.fetch("id") == "private_subject_history" }
    assert_equal "BLOCKED", history_check.fetch("state")
    assert_includes history_check.fetch("detail"), "1 subject-private path(s)"
    refute_includes JSON.generate(checks), "wenche"
  end

  def test_shallow_checkout_does_not_report_private_history_clean
    doctor = Studio::Doctor.new
    checks = []
    status = Struct.new(:success?).new(true)

    Studio::Subprocess.stub(:capture3, ->(*arguments, timeout:) {
      if arguments.include?("ls-files")
        ["", "", status]
      elsif arguments.include?("rev-parse")
        ["true", "", status]
      else
        flunk "a shallow checkout must not run a partial history scan"
      end
    }) do
      doctor.send(:private_media_check, checks)
    end

    history_check = checks.find { |check| check.fetch("id") == "private_subject_history" }
    assert_equal "INCONCLUSIVE", history_check.fetch("state")
    assert_includes history_check.fetch("detail"), "repository is shallow"
  end
end
