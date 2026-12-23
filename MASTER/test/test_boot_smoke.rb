# frozen_string_literal: true

require_relative "helper"
require "open3"
require "rbconfig"

class TestBootSmoke < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)

  def test_fix_container_boots_against_a_disposable_repository
    _out, err, status = Open3.capture3(RbConfig.ruby, File.join(ROOT, "MASTER", "tools", "boot_smoke.rb"), chdir: ROOT)
    assert status.success?, err
  end

  # `git commit -- PATHS` runs its hooks with GIT_INDEX_FILE set.
  def test_the_smoke_ignores_the_index_of_the_commit_that_runs_it
    Dir.mktmpdir do |dir|
      index = File.join(dir, "next-index")
      _out, err, status = Open3.capture3({ "GIT_INDEX_FILE" => index }, RbConfig.ruby,
                                         File.join(ROOT, "MASTER", "tools", "boot_smoke.rb"), chdir: ROOT)

      assert status.success?, err
      refute File.exist?(index), "the disposable repository wrote to the caller's index"
    end
  end

  # A phone, a bare image or a blocked registry may lack every optional gem. The
  # README promises that the CLI still boots there and names what it skipped.
  def test_the_cli_boots_and_reports_leads_without_optional_gems
    Dir.mktmpdir do |dir|
      %w[nokogiri vips ferrum webrick sass-embedded].each do |name|
        File.write(File.join(dir, "#{name}.rb"), "raise LoadError, 'cannot load such file -- #{name}'\n")
      end
      page = "MASTER/test/fixtures/laws/markup_class_names/good.html"
      script = "require './MASTER/lib/master'; Master::Scan.define_singleton_method(:fixture?) { |_| false }; " \
               "puts Master::Refinements.discover(root: '.', paths: ['#{page}']).size"
      out, status = Open3.capture2e(RbConfig.ruby, "-I", dir, "-e", script, chdir: ROOT)

      assert status.success?, out
      assert_includes out, "leads0: SKIPPED 1 markup files; nokogiri unavailable"
    end
  end

  def test_git_hooks_boot_the_smoke_with_the_running_interpreter
    # 2026-12-17: pre-commit and pre-push spawned MASTER/bin/ruby, which no
    # checkout ships, so the boot gate died with Errno::ENOENT instead of
    # booting MASTER. pre-commit was fixed upstream; this keeps both honest.
    %w[.githooks/pre-commit .githooks/pre-push].each do |hook|
      source = File.read(File.join(ROOT, hook))
      assert_includes source, "RbConfig.ruby", "#{hook} must run the smoke with the interpreter running the hook"
      refute_match(/File\.join\([^)]*"bin",\s*"ruby"/, source, "#{hook} spawns a phantom MASTER/bin/ruby")
    end
  end
end
