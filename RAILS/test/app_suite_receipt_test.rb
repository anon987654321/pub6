# frozen_string_literal: true

require "minitest/autorun"
require "stringio"
require_relative "run_apps"

class AppSuiteReceiptTest < Minitest::Test
  STATUS = Struct.new(:exitstatus) do
    def success? = exitstatus == 0
  end

  def run_suite(exitstatus, output, ledger: {})
    summary = StringIO.new
    suite = Operator::AppSuite.new(apps: ["amber"], io: summary)
    suite.define_singleton_method(:run_command) { |_| [output, 0, STATUS.new(exitstatus)] }
    suite.define_singleton_method(:read_ledger) { { "amber" => ledger } }
    [suite.run, summary.string]
  end

  def test_green_with_a_coverage_report
    exitstatus, out = run_suite(0, "2 runs, 4 assertions, 0 failures, 0 errors, 0 skips\nCoverage: 95%\n")
    assert_equal 0, exitstatus
    assert_includes out, "1/1 suite receipt(s)"
  end

  def test_green_receipt_does_not_hide_coverage_failure_or_termination
    [1, 2, nil].each do |status|
      exitstatus, out = run_suite(status, "2 runs, 4 assertions, 0 failures, 0 errors\n")
      assert_equal 1, exitstatus
      assert_includes out, "error"
    end
  end

  def test_no_tests_does_not_pass
    exitstatus, out = run_suite(0, "0 runs, 0 assertions, 0 failures, 0 errors\n")
    assert_equal 1, exitstatus
    assert_includes out, "empty"
  end

  def test_attributed_failure_stays_under_ledger_control
    failure = "Case#test_x [test/example_test.rb:3]\n2 runs, 4 assertions, 1 failures, 0 errors\n"
    assert_equal 1, run_suite(1, failure).first
    assert_equal 0, run_suite(1, failure, ledger: { "test/example_test.rb" => {} }).first
  end

  def test_unattributed_failure_does_not_pass
    exitstatus, _ = run_suite(1, "2 runs, 4 assertions, 1 failures, 0 errors\n")
    assert_equal 1, exitstatus
  end

  def test_each_stale_entry_counts_and_names_the_app
    green = "2 runs, 4 assertions, 0 failures, 0 errors\n"
    ledger = { "test/one_test.rb" => {}, "test/two_test.rb" => {} }
    exitstatus, out = run_suite(0, green, ledger: ledger)
    assert_equal 2, exitstatus
    assert_includes out, "amber/test/one_test.rb went green"
    assert_includes out, "amber/test/two_test.rb went green"
  end

  def test_runner_enforces_a_command_timeout
    suite = Operator::AppSuite.new(apps: ["amber"], timeout: 0.1)

    assert_raises(Shared::Subprocess::TimeoutError) do
      suite.send(:rails_command, {}, __dir__, "-e", "sleep 10")
    end
  end

  def test_only_a_missing_dartsass_task_skips_the_build
    suite = Operator::AppSuite.new(apps: ["amber"])

    def suite.rails_command(*) = ["Unrecognized command \"dartsass:build\"", "", STATUS.new(1)]
    assert_nil suite.send(:capture, {}, __dir__, "bin/rails", "dartsass:build")

    def suite.rails_command(*) = ["", "No such file or directory: application.scss", STATUS.new(1)]
    error = assert_raises(RuntimeError) { suite.send(:capture, {}, __dir__, "bin/rails", "dartsass:build") }
    assert_includes error.message, "application.scss"
  end
end
