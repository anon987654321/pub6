# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/inspection_commands"
require_relative "../lib/master/repo_tools"

class TestExternalRoot < Minitest::Test
  def setup
    @dir = File.realpath(Dir.mktmpdir)
    write("notes.txt", "external tracked content\n")
    system("git", "-C", @dir, "init", "-q") &&
      system("git", "-C", @dir, "config", "user.name", "Fixture") &&
      system("git", "-C", @dir, "config", "user.email", "fixture@example.invalid") &&
      system("git", "-C", @dir, "add", ".") &&
      system("git", "-C", @dir, "commit", "-qm", "fixture")
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def write(path, text)
    FileUtils.mkdir_p(File.dirname(File.join(@dir, path)))
    File.write(File.join(@dir, path), text)
  end

  def with_env(key, value)
    old = ENV[key]
    ENV[key] = value
    yield
  ensure
    old.nil? ? ENV.delete(key) : ENV[key] = old
  end

  def test_authorized_root_is_observed_read_only
    with_env("MASTER_EXTERNAL_ROOTS", @dir) do
      assert Master::ExternalRoot.authorized?(@dir)
      files = Master::ExternalRoot.tracked(@dir)
      assert_includes files, "notes.txt"
      write("change.txt", "changed\n")
      system("git", "-C", @dir, "add", "change.txt")
      refute_empty Master::ExternalRoot.changed(@dir)
    end
  end

  def test_unauthorized_root_is_refused
    refute Master::ExternalRoot.authorized?(@dir)
    assert_raises(ArgumentError) { Master::ExternalRoot.tracked(@dir) }
    assert_raises(ArgumentError) { Master::ExternalRoot.read_file(@dir, "notes.txt") }
    assert_raises(ArgumentError) { Master::ExternalRoot.grep(@dir, "external") }
    assert_raises(ArgumentError) { Master::ExternalRoot.changed(@dir) }
  end

  def test_read_file_from_authorized_root
    with_env("MASTER_EXTERNAL_ROOTS", @dir) do
      text = Master::ExternalRoot.read_file(@dir, "notes.txt")
      assert_equal "external tracked content\n", text
    end
  end

  def test_grep_in_authorized_root
    write("log.txt", "error: something failed\n")
    system("git", "-C", @dir, "add", "log.txt")
    with_env("MASTER_EXTERNAL_ROOTS", @dir) do
      hits, more = Master::ExternalRoot.grep(@dir, "error")
      assert_equal 1, hits.size
      assert_includes hits.first, "error: something failed"
    end
  end

  def test_non_git_root_is_refused
    outside = File.realpath(Dir.mktmpdir)
    with_env("MASTER_EXTERNAL_ROOTS", outside) do
      assert_raises(ArgumentError) { Master::ExternalRoot.tracked(outside) }
    end
    FileUtils.rm_rf(outside)
  end

  def test_root_outside_list_is_refused_even_if_git
    with_env("MASTER_EXTERNAL_ROOTS", "/tmp") do
      assert_raises(ArgumentError) { Master::ExternalRoot.tracked(@dir) }
    end
  end

  def test_env_with_multiple_roots
    other = File.realpath(Dir.mktmpdir)
    system("git", "-C", other, "init", "-q") &&
      system("git", "-C", other, "config", "user.name", "Fixture") &&
      system("git", "-C", other, "config", "user.email", "fixture@example.invalid")
    write_other = File.join(other, "other.txt")
    File.write(write_other, "other content\n")
    system("git", "-C", other, "add", "other.txt")
    system("git", "-C", other, "commit", "-qm", "other")

    with_env("MASTER_EXTERNAL_ROOTS", "#{@dir},#{other}") do
      assert Master::ExternalRoot.authorized?(@dir)
      assert Master::ExternalRoot.authorized?(other)
      files = Master::ExternalRoot.tracked(other)
      assert_includes files, "other.txt"
    end
  ensure
    FileUtils.rm_rf(other) if other
  end

  def test_a_missing_root_in_the_list_does_not_revoke_the_valid_ones
    with_env("MASTER_EXTERNAL_ROOTS", "/nonexistent/master-external-root,#{@dir}") do
      assert_equal [@dir], Master::ExternalRoot.authorized_roots
      assert Master::ExternalRoot.authorized?(@dir)
      refute Master::ExternalRoot.authorized?("/nonexistent/master-external-root")
    end
  end

  def test_default_env_without_list_yields_no_roots
    with_env("MASTER_EXTERNAL_ROOTS", nil) do
      refute Master::ExternalRoot.authorized?(@dir)
    end
  end
end
