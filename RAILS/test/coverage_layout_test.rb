# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "fileutils"
require "open3"
require "rbconfig"

# __shared/test/coverage.rb ran on vm23 as "unknown Rails app brgen": it looked
# for <root>/brgen, and the deploy copy-tree keeps the app at <root>/app beside
# __shared. This runs the real file against a temp tree in each layout, with a
# stand-in for simplecov, so no gem and no Rails boot is needed.
class CoverageLayoutTest < Minitest::Test
  SOURCE = File.expand_path("../__shared/test/coverage.rb", __dir__)
  FAKE_SIMPLECOV = <<~RUBY
    module SimpleCov
      def self.root(path) = puts("root=\#{path}")
      def self.coverage_path(path) = puts("path=\#{path}")
      def self.command_name(name) = puts("command=\#{name}")
      def self.start(*) = nil

      # b4f8012f raises the merge window so a slow unit suite does not age out
      # before its system sibling reads it; the stand-in mirrors the call.
      def self.merge_timeout(seconds) = puts("merge_timeout=\#{seconds}")

      # dc116eb2 routes the template compiler's skips to a log, so the stand-in
      # has to reproduce the ViewCoverage namespace the real gem defines.
      module ViewCoverage
        module TemplateCompiler
        end
      end
    end
  RUBY

  def run_in(layout_dir, app:, cwd:, part: nil, extra_env: {})
    Dir.mktmpdir do |tmp|
      FileUtils.mkdir_p(File.join(tmp, "stub"))
      File.write(File.join(tmp, "stub", "simplecov.rb"), FAKE_SIMPLECOV)
      FileUtils.mkdir_p(File.join(tmp, "root", "__shared", "test"))
      FileUtils.cp(SOURCE, File.join(tmp, "root", "__shared", "test", "coverage.rb"))
      FileUtils.mkdir_p(File.join(tmp, "root", layout_dir, "config"))
      FileUtils.touch(File.join(tmp, "root", layout_dir, "config", "application.rb"))

      out, err, status = Open3.capture3(
        { "PUB5_CI_APP" => app, "PUB5_COVERAGE_PATH" => nil, "PUB5_COVERAGE_PART" => part }.merge(extra_env),
        RbConfig.ruby, "-I", File.join(tmp, "stub"), File.join(tmp, "root", "__shared", "test", "coverage.rb"),
        chdir: File.join(tmp, "root", cwd)
      )

      [status, out.gsub(File.join(tmp, "root"), "ROOT"), err]
    end
  end

  def test_monorepo_layout_finds_RAILS_app_dir
    status, out, err = run_in("brgen", app: "brgen", cwd: "brgen")
    assert status.success?, err
    assert_includes out, "command=brgen:rails"
    # The merge window is the deliberate half of b4f8012f: pin it so the
    # stand-in cannot silently drift from the real gem surface again.
    assert_includes out, "merge_timeout=3600"
  end

  # bin/ci's system_test run must not overwrite rails_test's result.
  def test_a_named_part_gets_its_own_command_name
    status, out, err = run_in("brgen", app: "brgen", cwd: "brgen", part: "system")
    assert status.success?, err
    assert_includes out, "command=brgen:rails:system"
  end

  def test_copy_tree_layout_finds_the_app_dir_named_app
    status, out, err = run_in("app", app: "brgen", cwd: "app")
    assert status.success?, err
    # Outside CI a focused run lands beside the ci report, not on top of it
    # (coverage.rb's 2026-12-19 incident: a local run wrote coverage.json
    # while bin/ci was between its parts).
    assert_match %r{^path=.*/coverage/brgen-local$}, out

    # Under CI=true the collated report keeps the app's own name.
    status, out, err = run_in("app", app: "brgen", cwd: "app", extra_env: { "CI" => "true" })
    assert status.success?, err
    assert_match %r{^path=.*/coverage/brgen$}, out
  end

  def test_an_app_with_no_directory_is_still_refused
    status, _out, err = run_in("elsewhere", app: "brgen", cwd: "elsewhere")
    refute status.success?
    assert_includes err, "unknown Rails app"
  end
end
