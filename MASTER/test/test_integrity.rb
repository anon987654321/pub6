# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "stringio"
require "open3"
require_relative "../checks/integrity"
require_relative "../checks/lib/source/schema_migration"

class IntegrityTest < Minitest::Test
  def test_leaf_exit_codes_render_all_outcomes
    previous = ENV.delete("CHECK_STRICT_INCONCLUSIVE")
    result = Deploy::CheckResult.new.checked!
    output, = capture_io { assert_equal 0, result.render_exit_code("source checks passed") }
    assert_includes output, "source checks passed"

    result = Deploy::CheckResult.new.inconclusive!("nothing read")
    output, errors = capture_io { assert_equal 3, result.render_exit_code("source checks passed") }
    refute_includes output, "source checks passed"
    assert_includes errors, "nothing read"

    ENV["CHECK_STRICT_INCONCLUSIVE"] = "1"
    capture_io { assert_equal 1, result.render_exit_code("measured") }
    failed = Deploy::CheckResult.new
    failed.fail("unsafe")
    capture_io { assert_equal 1, failed.render_exit_code }
    errored = Deploy::CheckResult.new.errored!("broken check")
    capture_io { assert_equal 1, errored.render_exit_code }
  ensure
    ENV["CHECK_STRICT_INCONCLUSIVE"] = previous
  end

  def test_route_controllers_may_come_from_the_mounted_shared_engine
    Dir.mktmpdir do |root|
      app = File.join(root, "RAILS/app")
      shared = File.join(root, "RAILS/__shared/app/controllers")
      FileUtils.mkdir_p([File.join(app, "config"), shared])
      File.write(File.join(app, "config/routes.rb"), "get 'about', to: 'pages#about'\n")
      File.write(File.join(shared, "pages_controller.rb"), "")
      check = Deploy::SchemaMigrationCheck.new(root:)

      result = Deploy::CheckResult.new
      check.send(:route_controllers, app, result, "app")
      assert_equal ["app: route target pages#about missing controller"], result.failures

      File.write(File.join(app, "Gemfile"), %(gem "rails-shared", path: "../__shared"\n))
      result = Deploy::CheckResult.new
      check.send(:route_controllers, app, result, "app")
      assert_empty result.failures
    end
  end

  def test_foreign_key_entrypoint_refuses_production
    path = File.expand_path("../checks/lib/source/phantom_foreign_keys.rb", __dir__)
    output, status = Open3.capture2e({ "MASTER_PRODUCTION" => "1" }, RbConfig.ruby, path)
    assert_equal 1, status.exitstatus
    assert_includes output, "REFUSED production host"
    refute_includes output, "source checks passed"
  end

  def test_measured_success_does_not_erase_release_gaps
    with_checks("pass.rb" => "puts 'measured'\n") do |root|
      status, output = run_checks(root, { "pass" => ["pass.rb"] }, gaps: ["rollback"])
      assert_equal 3, status
      assert_includes output, "pass PASS"
      assert_includes output, "measured"
      assert_includes output, "INCONCLUSIVE - rollback"
      refute_includes output, "integrity: clean"
    end
  end

  def test_failure_wins_over_incomplete_and_remaining_checks_run
    with_checks("partial.rb" => "exit 3\n", "failed.rb" => "puts 'x' * 10000; exit 7\n", "later.rb" => "puts 'later'\n") do |root|
      status, output = run_checks(root, { "partial" => ["partial.rb"], "failure" => ["failed.rb"], "later" => ["later.rb"] })
      assert_equal 1, status
      assert_includes output, "integrity: incomplete - partial"
      assert_includes output, "integrity: FAIL - failure"
      assert_includes output, "x" * 10000
      assert_includes output, "later PASS"
    end
  end

  def test_missing_check_is_failure_and_empty_selection_is_inconclusive
    with_checks({}) do |root|
      status, output = run_checks(root, { "missing" => ["missing.rb"] })
      assert_equal 1, status
      assert_includes output, "required check missing: missing.rb"
      status, output = run_checks(root, {})
      assert_equal 3, status
      refute_includes output, "integrity: clean"
    end
  end

  def test_strict_mode_rejects_incomplete_coverage
    previous = ENV["CHECK_STRICT_INCONCLUSIVE"]
    ENV["CHECK_STRICT_INCONCLUSIVE"] = "1"
    with_checks("partial.rb" => "exit 3\n") do |root|
      output = StringIO.new
      assert_equal 1, Deploy::Integrity.run({ "partial" => ["partial.rb"] }, root:, io: output)
      assert_includes output.string, "FAIL - incomplete coverage"
    end
  ensure
    ENV["CHECK_STRICT_INCONCLUSIVE"] = previous
  end

  def test_production_refuses_before_any_subprocess
    previous = ENV["MASTER_PRODUCTION"]
    ENV["MASTER_PRODUCTION"] = "1"
    error = assert_raises(ArgumentError) { Deploy::Integrity.run({}, root: "/nonexistent") }
    assert_includes error.message, "REFUSED production host"
  ensure
    ENV["MASTER_PRODUCTION"] = previous
  end

  private

  def with_checks(files)
    Dir.mktmpdir do |root|
      files.each { |name, body| File.write(File.join(root, name), body) }
      yield root
    end
  end

  def run_checks(root, checks, gaps: [])
    previous = ENV.delete("CHECK_STRICT_INCONCLUSIVE")
    output = StringIO.new
    status = Deploy::Integrity.run(checks, root:, io: output, gaps:)
    [status, output.string]
  ensure
    ENV["CHECK_STRICT_INCONCLUSIVE"] = previous
  end
end
