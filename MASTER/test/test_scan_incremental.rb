# frozen_string_literal: true

require_relative "helper"
require "tmpdir"
require "fileutils"
require "open3"

class TestScanIncremental < Minitest::Test
  def test_changed_files_without_base_returns_full_list
    Dir.mktmpdir do |root|
      init_repo(root)
      File.write(File.join(root, "a.rb"), "a = 1\n")
      File.write(File.join(root, "b.rb"), "b = 2\n")
      git(root, "add", ".")
      git(root, "commit", "-m", "initial")

      full = Master::Scan.files(root, ["."])
      same = Master::Scan.changed_files(root, paths: ["."], base: nil)
      assert_equal full, same
    end
  end

  def test_changed_files_restricts_to_diff_since_base
    Dir.mktmpdir do |root|
      init_repo(root)
      File.write(File.join(root, "stable.rb"), "stable = true\n")
      File.write(File.join(root, "touch.rb"), "v = 1\n")
      git(root, "add", ".")
      git(root, "commit", "-m", "base")
      base = git(root, "rev-parse", "HEAD").strip

      File.write(File.join(root, "touch.rb"), "v = 2\n")
      File.write(File.join(root, "new.rb"), "new = true\n")
      git(root, "add", ".")
      git(root, "commit", "-m", "delta")

      changed = Master::Scan.changed_files(root, paths: ["."], base: base)
      assert_includes changed, "touch.rb"
      assert_includes changed, "new.rb"
      refute_includes changed, "stable.rb"
    end
  end

  def test_changed_files_includes_unstaged_edits
    Dir.mktmpdir do |root|
      init_repo(root)
      File.write(File.join(root, "a.rb"), "a = 1\n")
      git(root, "add", ".")
      git(root, "commit", "-m", "base")
      base = git(root, "rev-parse", "HEAD").strip

      File.write(File.join(root, "a.rb"), "a = 2\n") # unstaged

      changed = Master::Scan.changed_files(root, paths: ["."], base: base)
      assert_equal ["a.rb"], changed
    end
  end

  def test_changed_files_does_not_expand_beyond_path_scope
    Dir.mktmpdir do |root|
      init_repo(root)
      FileUtils.mkdir_p(File.join(root, "in"))
      FileUtils.mkdir_p(File.join(root, "out"))
      File.write(File.join(root, "in", "x.rb"), "x = 1\n")
      File.write(File.join(root, "out", "y.rb"), "y = 1\n")
      git(root, "add", ".")
      git(root, "commit", "-m", "base")
      base = git(root, "rev-parse", "HEAD").strip

      File.write(File.join(root, "in", "x.rb"), "x = 2\n")
      File.write(File.join(root, "out", "y.rb"), "y = 2\n")
      git(root, "add", ".")
      git(root, "commit", "-m", "delta")

      changed = Master::Scan.changed_files(root, paths: ["in"], base: base)
      assert_equal ["in/x.rb"], changed
    end
  end

  def init_repo(root)
    git(root, "init")
    git(root, "config", "user.email", "test@example.com")
    git(root, "config", "user.name", "Test")
  end

  def git(root, *args)
    out, err, status = Open3.capture3("git", "-C", root, *args)
    raise "git #{args.join(' ')} failed: #{err}" unless status.success?
    out
  end
end
