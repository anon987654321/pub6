# frozen_string_literal: true

require_relative "helper"
require_relative "../tools/token_guard"
require "open3"

class TestTokenGuard < Minitest::Test
  include TestHelpers

  GUARD = File.expand_path("../tools/token_guard.rb", __dir__)

  def setup
    @dir = Dir.mktmpdir
    git_repo(@dir)
    File.write(File.join(@dir, "README.md"), "fixture\n")
    system("git", "-C", @dir, "add", "README.md", exception: true)
    system("git", "-C", @dir, "commit", "-qm", "base", exception: true)
  end

  def teardown = FileUtils.rm_rf(@dir)

  def test_secret_detector_is_available
    refute_nil Master::TokenGuard::LAW
  end

  def test_clean_staged_change_passes
    stage("app.rb", "puts 1\n")
    assert_equal 0, guard.last.exitstatus
  end

  def test_added_line_that_looks_like_a_diff_header_is_scanned
    secret = "ghp_" + ("a" * 36)
    stage("notes.md", "++ token: \"#{secret}\"\n")
    _out, err, status = guard
    assert_equal 1, status.exitstatus
    assert_includes err, "notes.md:1"
    refute_includes err, secret
  end

  def test_staged_credential_is_refused_without_printing_it
    secret = "ghp_" + ("a" * 36)
    stage("config.yml", "token: \"#{secret}\"\n")
    _out, err, status = guard
    assert_equal 1, status.exitstatus
    assert_includes err, "config.yml:1"
    refute_includes err, secret
  end

  def test_plain_password_assignment_is_refused
    stage("config/database.yml", "password: \"hunter2hunter2\"\n")
    _out, err, status = guard
    assert_equal 1, status.exitstatus
    assert_includes err, "config/database.yml:1"
  end

  def test_fixture_credential_is_not_refused
    stage("MASTER/test/fixtures/laws/secret_in_source/bad.yml", "database:\n  password: \"hunter2hunter2\"\n")
    assert_equal 0, guard.last.exitstatus
  end

  def test_range_mode_scans_committed_added_lines
    secret = "ghp_" + ("a" * 36)
    stage("config.yml", "token: \"#{secret}\"\n")
    system("git", "-C", @dir, "commit", "-qm", "fixture", exception: true)
    _out, err, status = guard("--range", "HEAD~1..HEAD")
    assert_equal 1, status.exitstatus
    assert_includes err, "config.yml:1"
    refute_includes err, secret
  end

  def test_range_mode_refuses_a_credential_removed_later_in_the_same_push
    commit("config.yml", "token: \"#{KEY}\"\n")
    commit("config.yml", "token: none\n")
    assert_range_refused("HEAD~2..HEAD", "config.yml:1")
  end

  def test_a_line_outside_utf8_does_not_hide_a_credential
    commit("latin.txt", "caf\xE9\n".b)
    commit("config.yml", "token: \"#{KEY}\"\n")
    assert_range_refused("HEAD~2..HEAD", "config.yml:1")
  end

  def test_an_accented_path_is_scanned_and_named
    commit("é t.yml", "token: \"#{KEY}\"\n")
    assert_range_refused("HEAD~1..HEAD", "é t.yml:1")
  end

  def test_an_external_diff_driver_cannot_empty_the_scan
    system("git", "-C", @dir, "config", "diff.external", "true", exception: true)
    commit("config.yml", "token: \"#{KEY}\"\n")
    assert_range_refused("HEAD~1..HEAD", "config.yml:1")
  end

  def test_a_credential_added_while_resolving_a_merge_is_refused
    git = ->(*args) { system("git", "-C", @dir, *args, out: File::NULL, err: File::NULL) }
    git.call("checkout", "-qb", "side")
    commit("config.yml", "side: 1\n")
    git.call("checkout", "-q", "-")
    commit("config.yml", "main: 1\n")
    refute git.call("merge", "-q", "side"), "the fixture must conflict"
    commit("config.yml", "token: \"#{KEY}\"\n")
    assert_range_refused("HEAD~1..HEAD", "config.yml:1")
  end

  private

  KEY = ("ghp_" + ("a" * 36)).freeze

  def commit(path, content)
    stage(path, content)
    system("git", "-C", @dir, "commit", "-qm", "fixture", exception: true)
  end

  def assert_range_refused(range, location)
    _out, err, status = guard("--range", range)
    err = err.dup.force_encoding("UTF-8")
    assert_equal 1, status.exitstatus, err
    assert_includes err, location
    refute_includes err, KEY
  end

  def stage(path, content)
    full = File.join(@dir, path)
    FileUtils.mkdir_p(File.dirname(full))
    File.write(full, content)
    system("git", "-C", @dir, "add", "--", path, exception: true)
  end

  def guard(*args)
    Open3.capture3(RbConfig.ruby, GUARD, *args, chdir: @dir)
  end
end
