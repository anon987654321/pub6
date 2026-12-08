# frozen_string_literal: true

require "minitest/autorun"
require "stringio"
require "tmpdir"
require "fileutils"
require_relative "../lib/master/release_plan"

class TestReleasePlan < Minitest::Test
  def test_unknown_target_is_refused
    with_checkout do |root|
      plan = Deploy::ReleasePlan.new(root: root, io: StringIO.new)
      assert_raises(ArgumentError) { plan.run("../outside") }
    end
  end

  def test_production_refusal_precedes_inventory_and_git
    old = ENV["MASTER_PRODUCTION"]
    ENV["MASTER_PRODUCTION"] = "1"
    plan = Deploy::ReleasePlan.new(root: "/nonexistent", io: StringIO.new)
    error = assert_raises(ArgumentError) { plan.run("all") }
    assert_includes error.message, "production host"
  ensure
    ENV["MASTER_PRODUCTION"] = old
  end

  def test_clean_main_selects_only_requested_group_and_never_claims_release_ready
    with_checkout do |root|
      out = StringIO.new
      gaps = Deploy::ReleasePlan.new(root: root, io: out).run("rails")

      assert_includes out.string, "app0: brgen RAILS/brgen brgen.no"
      refute_includes out.string, "app0: master"
      assert_includes out.string, "git0: clean"
      refute_includes gaps, "checkout must be clean on main at cached origin/main"
      assert_includes gaps, "fresh origin/main and target host identity not verified"
      assert_includes gaps, "master: native web migration and rollback not verified"
      assert_includes out.string, "no SSH, builds or production changes"
    end
  end

  def test_dirty_checkout_and_native_migration_are_reported
    with_checkout do |root|
      File.write(File.join(root, "RAILS/brgen/bin/ci"), "changed")
      out = StringIO.new
      gaps = Deploy::ReleasePlan.new(root: root, io: out).run("all")

      assert_includes gaps, "checkout must be clean on main at cached origin/main"
      assert_includes gaps, "master: native web migration and rollback not verified"
      assert_includes out.string, " M RAILS/brgen/bin/ci"
    end
  end

  def test_complete_native_source_and_legacy_config_do_not_prove_migration
    with_checkout do |root|
      Deploy::MasterRelease::REQUIRED.each do |path|
        full = File.join(root, path)
        FileUtils.mkdir_p(File.dirname(full))
        File.write(full, "fixture")
      end
      FileUtils.mkdir_p(File.join(root, "MASTER/web/config"))
      File.write(File.join(root, "MASTER/web/config/application.rb"), "legacy fixture")
      git(root, "add", ".")
      git(root, "commit", "-qm", "complete native inventory")
      git(root, "update-ref", "refs/remotes/origin/main", "HEAD")
      gaps = Deploy::ReleasePlan.new(root: root, io: StringIO.new).run("all")
      refute gaps.any? { |gap| gap.include?("committed native source missing or unsafe") }
      assert_includes gaps, "master: native web migration and rollback not verified"
    end
  end

  def test_missing_relayd_and_master_ci_are_explicit_gaps
    with_checkout do |root|
      gaps = Deploy::ReleasePlan.new(root: root, io: StringIO.new).run("master")
      assert_includes gaps, "relayd mirror missing"
      assert_includes gaps, "master: executable workstation CI entrypoint missing"
    end
  end

  def test_git_environment_cannot_redirect_plan
    with_checkout do |root|
      previous = ENV["GIT_DIR"]
      ENV["GIT_DIR"] = File.join(root, "nonexistent")
      out = StringIO.new
      Deploy::ReleasePlan.new(root: root, io: out).run("all")
      assert_includes out.string, "git0: clean"
    ensure
      ENV["GIT_DIR"] = previous
    end
  end

  def test_mirror_only_plan_pins_tree_without_selecting_apps
    with_checkout do |root|
      out = StringIO.new
      gaps = Deploy::ReleasePlan.new(root: root, io: out).run("openbsd")
      assert_match(/source0: OPENBSD\/mirror tree [0-9a-f]{40,64}/, out.string)
      refute_includes out.string, "app0:"
      assert_includes gaps, "fresh origin/main and target host identity not verified"
    end
  end

  def test_all_plan_pins_application_shared_and_mirror_trees
    with_checkout do |root|
      out = StringIO.new
      Deploy::ReleasePlan.new(root: root, io: out).run("all")
      %w[RAILS/master RAILS/brgen RAILS/__shared OPENBSD/mirror].each do |path|
        assert_match(/source0: #{Regexp.escape(path)} tree [0-9a-f]{40,64}/, out.string)
      end
    end
  end

  def test_missing_mirror_is_an_explicit_admission_gap
    with_checkout do |root|
      FileUtils.rm_r(File.join(root, "OPENBSD/mirror"))
      git(root, "add", "-A")
      git(root, "commit", "-qm", "remove mirror")
      gaps = Deploy::ReleasePlan.new(root: root, io: StringIO.new).run("openbsd")
      assert_includes gaps, "OPENBSD/mirror: committed source tree missing or unsafe"
    end
  end

  private

  def with_checkout
    skip "production" if Master::ProductionHost.detected?
    Dir.mktmpdir do |root|
      checkout_fixture_files(root)
      git(root, "init", "-q", "-b", "main")
      git(root, "add", ".")
      git(root, "commit", "-qm", "fixture")
      git(root, "update-ref", "refs/remotes/origin/main", "HEAD")
      yield root
    end
  end

  def checkout_fixture_files(root)
    FileUtils.mkdir_p(File.join(root, "MASTER/data"))
    FileUtils.mkdir_p(File.join(root, "RAILS/brgen/bin"))
    FileUtils.mkdir_p(File.join(root, "RAILS/master"))
    FileUtils.mkdir_p(File.join(root, "OPENBSD/mirror/etc"))
    FileUtils.mkdir_p(File.join(root, "RAILS/__shared"))
    File.write(File.join(root, "RAILS/master/index.html"), "<html></html>")
    File.write(File.join(root, "OPENBSD/mirror/etc/httpd.conf"), "# fixture\n")
    File.write(File.join(root, "RAILS/__shared/README.md"), "fixture\n")
    File.write(File.join(root, "RAILS/brgen/bin/ci"), "#!/bin/sh\nexit 0\n")
    File.chmod(0o755, File.join(root, "RAILS/brgen/bin/ci"))
    write_operator_manifests(root)
  end

  def write_operator_manifests(root)
    File.write(File.join(root, "RAILS/apps.yml"), <<~YAML)
      apps:
        master:
          domain: ai.brgen.no
          port: 53187
          deploy_script: RAILS/master/master.sh
          deploy_root: RAILS/master
        brgen:
          domain: brgen.no
          port: 38182
          deploy_script: RAILS/brgen/brgen.sh
          deploy_root: RAILS/brgen
    YAML
    File.write(File.join(root, "MASTER/data/operator.yml"), <<~YAML)
      meta:
        vps: dev@brgen.no
        ssh_identity_file: /nonexistent/test-key
    YAML
  end

  def git(root, *args)
    output, status = Open3.capture2e("git", "-C", root, "-c", "user.name=fixture",
                                   "-c", "user.email=fixture@example.invalid", *args)
    assert status.success?, output
  end
end
