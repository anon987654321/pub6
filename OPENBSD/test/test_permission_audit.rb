# frozen_string_literal: true

require "minitest/autorun"
require "fileutils"
require "tmpdir"
require_relative "../lib/permission_audit"

class TestPermissionAudit < Minitest::Test
  def audit(secrets: [], private_dirs: [], daemon_logs: [])
    Deploy::PermissionAudit.failures(secrets:, private_dirs:, daemon_logs:, daemon_user: "master")
  end

  def test_the_modes_the_scripts_write_pass
    assert_empty audit(
      secrets: [{ path: "/etc/brgen.env", mode: 0o100640 }],
      private_dirs: [{ path: "/home/brgen/app/storage", mode: 0o040750 }],
      daemon_logs: [{ path: "/home/dev/pub5/MASTER/.master/tts-worker-0.log", owner: "master" }]
    )
  end

  def test_a_world_readable_secret_fails
    lines = audit(secrets: [{ path: "/etc/master.env", mode: 0o100644 }])

    assert_equal 1, lines.size
    assert_includes lines.first, "/etc/master.env is 0644"
  end

  # The state the app homes were in until 2026-08-25.
  def test_a_world_readable_storage_directory_fails
    refute_empty audit(private_dirs: [{ path: "/home/amber/app/storage", mode: 0o040755 }])
  end

  # The 2026-09-09 TTS outage: the daemon could not write its own log.
  def test_a_private_secret_must_be_root_owned_and_app_grouped
    failures = audit(
      secrets: [{
        path: "/etc/brgen.env", mode: 0o100640,
        owner: "root", group: "brgen",
        expected_owner: "root", expected_group: "brgen"
      }]
    )

    assert_empty failures
  end

  def test_a_private_secret_with_the_wrong_owner_fails
    failures = audit(
      secrets: [{
        path: "/etc/brgen.env", mode: 0o100600,
        owner: "nobody", group: "brgen",
        expected_owner: "root", expected_group: "brgen"
      }]
    )

    assert_equal 1, failures.length
    assert_includes failures.first, "owned by nobody, expected root"
  end

  def test_a_private_secret_with_the_wrong_group_fails
    failures = audit(
      secrets: [{
        path: "/etc/brgen.env", mode: 0o100640,
        owner: "root", group: "wheel",
        expected_owner: "root", expected_group: "brgen"
      }]
    )

    assert_equal 1, failures.length
    assert_includes failures.first, "has group wheel, expected brgen"
  end

  def test_private_storage_must_be_owned_by_its_app_user
    failures = audit(
      private_dirs: [{
        path: "/home/amber/app/storage", mode: 0o040750,
        owner: "root", expected_owner: "amber"
      }]
    )

    assert_equal 1, failures.length
    assert_includes failures.first, "owned by root, expected amber"
  end

  def test_symlinked_permission_targets_are_refused
    failures = audit(
      secrets: [{
        path: "/etc/brgen.env", mode: 0o120777,
        owner: "root", group: "brgen", symlink: true,
        expected_owner: "root", expected_group: "brgen"
      }]
    )

    assert_equal 1, failures.length
    assert_includes failures.first, "is a symlink"
  end

  def test_path_component_symlinks_are_found_not_only_leaf_symlinks
    Dir.mktmpdir("permission-audit") do |tmp|
      # macOS /var is itself a symlink; start from the real path.
      root = File.realpath(tmp)
      real_dir = File.join(root, "real")
      FileUtils.mkdir_p(real_dir)
      target = File.join(real_dir, "brgen.env")
      File.write(target, "SECRET_KEY_BASE=private\n")
      redirected = File.join(root, "redirected")
      File.symlink(real_dir, redirected)

      refute Deploy::PermissionAudit.path_contains_symlink?(target)
      assert Deploy::PermissionAudit.path_contains_symlink?(File.join(redirected, "brgen.env"))
      assert Deploy::PermissionAudit.path_contains_symlink?(File.join(redirected, "missing.env"))
    end
  end

  def test_a_daemon_log_owned_by_root_fails
    lines = audit(daemon_logs: [{ path: ".master/tts-worker-1.log", owner: "root" }])

    assert_includes lines.first, "owned by root"
  end
end
