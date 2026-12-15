# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "rbconfig"
require "stringio"
require "tmpdir"
require_relative "../../../MASTER/tools/rails/ci"

class CiGuardTest < Minitest::Test
  ROOT = File.expand_path("../../..", __dir__)

  def test_every_ci_entrypoint_refuses_before_loading_gems
    %w[master brgen amber bsdports].each do |app|
      output, status = Open3.capture2e(
        { "MASTER_PRODUCTION" => "1", "PUB5_CI_GUARD" => "0" },
        RbConfig.ruby, File.join(ROOT, "RAILS", app, "bin", "ci")
      )
      refute status.success?, app
      assert_includes output, "production host: CI prohibited", app
    end
  end

  def test_fleet_refuses_before_reading_inventory
    output, status = Open3.capture2e(
      { "MASTER_PRODUCTION" => "1" },
      RbConfig.ruby, File.join(ROOT, "MASTER/tools/rails/ci.rb")
    )
    refute status.success?
    assert_includes output, "production host: CI prohibited"
  end

  def test_direct_runner_refuses_production
    previous = ENV["MASTER_PRODUCTION"]
    ENV["MASTER_PRODUCTION"] = "1"
    _out, err = capture_io do
      assert_raises(SystemExit) { Master::RailsCI.new("fixture") }
    end
    assert_includes err, "production host: CI prohibited"
  ensure
    ENV["MASTER_PRODUCTION"] = previous
  end

  def test_freeze_bundle_rejects_missing_lock_before_boot
    Dir.mktmpdir do |directory|
      output, status = Open3.capture2e(
        RbConfig.ruby, "-r", File.join(ROOT, "MASTER/tools/rails/ci"),
        "-e", "Master::RailsCI.freeze_bundle!(ARGV.fetch(0))", directory
      )
      refute status.success?
      assert_includes output, "missing Gemfile.lock"
    end
  end

  def test_freeze_bundle_selects_the_app_lock_and_frozen_mode
    Dir.mktmpdir do |directory|
      File.write(File.join(directory, "Gemfile.lock"), "")
      output, status = Open3.capture2e(
        RbConfig.ruby, "-r", File.join(ROOT, "MASTER/tools/rails/ci"),
        "-e", 'Master::RailsCI.freeze_bundle!(ARGV.fetch(0)); puts ENV.values_at("BUNDLE_GEMFILE", "BUNDLE_FROZEN")', directory
      )
      assert status.success?, output
      # macOS keeps its temp directory behind a symlink, and chdir resolves it.
      assert_equal [File.join(File.realpath(directory), "Gemfile"), "true"], output.lines.map(&:chomp)
    end
  end

  def test_runner_retains_complete_output_and_continues_after_failure
    out = StringIO.new
    runner = Master::RailsCI.new("fixture", io: out)
    runner.step("bad", RbConfig.ruby, "-e", "puts 'x' * 10000; exit 7")
    runner.step("good", RbConfig.ruby, "-e", "puts 'later'")
    refute runner.success?
    assert_includes out.string, "x" * 10000
    assert_includes out.string, "FAIL (7)"
    assert_includes out.string, "later"
    assert_includes out.string, "1 of 2 steps passed"
  end

  def test_missing_executable_and_empty_run_do_not_pass
    runner = Master::RailsCI.new("fixture", io: StringIO.new)
    refute runner.success?
    runner.step("missing", "/nonexistent/pub6-ci-tool")
    refute runner.success?
  end

  def test_timeout_is_not_success
    out = StringIO.new
    runner = Master::RailsCI.new("fixture", io: out, timeout: 0.05)
    runner.step("slow", RbConfig.ruby, "-e", "sleep 10")
    refute runner.success?
    assert_includes out.string, "FAIL (124)"
  end
end
