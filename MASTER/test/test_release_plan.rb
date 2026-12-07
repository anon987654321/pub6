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

  private

  def with_checkout
    skip "production" if Master::ProductionHost.detected?
    Dir.mktmpdir do |root|
      write_checkout_fixture(root)
      git(root, "init", "-q", "-b", "main")
      git(root, "add", ".")
      git(root, "commit", "-qm", "fixture")
      git(root, "update-ref", "refs/remotes/origin/main", "HEAD")
      yield root
    end
  end

  # Inventory, operator config, CI entrypoint and MASTER web tree for one app.
  def write_checkout_fixture(root)
    FileUtils.mkdir_p(File.join(root, "OPENBSD/data"))
    FileUtils.mkdir_p(File.join(root, "RAILS/brgen/bin"))
    FileUtils.mkdir_p(File.join(root, "MASTER/web"))
    File.write(File.join(root, "RAILS/brgen/bin/ci"), "#!/bin/sh\nexit 0\n")
    File.chmod(0o755, File.join(root, "RAILS/brgen/bin/ci"))
    File.write(File.join(root, "RAILS/apps.yml"), <<~YAML)
      apps:
        master:
          domain: ai.brgen.no
          port: 53187
          deploy_script: OPENBSD/bin/vps_deploy_master.sh
          deploy_root: MASTER/web
        brgen:
          domain: brgen.no
          port: 38182
          deploy_script: RAILS/brgen/brgen.sh
          deploy_root: RAILS/brgen
    YAML
    File.write(File.join(root, "OPENBSD/data/operator.yml"), <<~YAML)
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
