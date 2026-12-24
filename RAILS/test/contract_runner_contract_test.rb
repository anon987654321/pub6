# frozen_string_literal: true

require "minitest/autorun"
require_relative "run_all"

class ContractRunnerContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)

  def source
    @source ||= File.read(File.join(ROOT, "test", "run_all.rb"))
  end

  def test_contract_runner_isolated_per_file_uses_shared_bounded_capture
    assert_includes source, "Shared::Subprocess.capture2e"
    assert_includes source, "timeout: TIMEOUT"
    refute_includes source, "Open3.popen2e"
    refute_includes source, "Timeout.timeout"
    refute_includes source, "def kill_group"
  end

  def test_contract_runner_can_replay_passing_files_with_deterministic_seeds
    assert_includes source, 'REPLAY = Integer(ENV.fetch("CONTRACT_REPLAY", "0"))'
    assert_includes source, "Digest::SHA256.hexdigest"
    assert_includes source, %(["--seed", seed.to_s])
    assert_includes source, ":flake"
  end

  def test_flake_is_not_a_pass
    assert_includes source, "outcome.status == :pass && REPLAY.positive?"
    assert_includes source, "outcome.status != :pass"
  end
  class ExitStatus
    def initialize(success) = @success = success
    def success? = @success
  end

  def build_outcome(output, success: true)
    status = ExitStatus.new(success)
    Operator::ContractSuite.new.send(:build, "synthetic_test.rb", output, status)
  end

  def test_a_toolchain_red_is_inconclusive_and_asks_for_no_ledger_entry
    output = <<~REPORT
      8 runs, 87 assertions, 1 failures, 0 errors, 0 skips
      contract runner Ruby is older than the lint target.
      Expected #<Gem::Version "3.4"> to be <= #<Gem::Version "3.3.14">.
    REPORT
    outcome = build_outcome(output, success: false)
    assert_equal :fail, outcome.status
    assert Operator::ContractSuite.toolchain_gap?(outcome)
    assert_empty Operator::RedLedger.violations([outcome])
  end

  def test_a_red_without_a_toolchain_reason_still_asks_for_a_ledger_entry
    outcome = build_outcome("8 runs, 87 assertions, 1 failures, 0 errors, 0 skips\n", success: false)
    refute Operator::ContractSuite.toolchain_gap?(outcome)
    assert_equal 1, Operator::RedLedger.violations([outcome]).size
  end

  def test_failed_report_cannot_hide_missing_or_invalid_contracts
    Dir.mktmpdir do |dir|
      dir = File.realpath(dir)
      file = File.join(dir, "a_test.rb")
      File.write(file, "")
      report = File.join(dir, "report.json")
      row = { file: "a_test.rb", status: "fail", runs: 1, assertions: 1, failures: 1 }
      read = -> { Operator::ContractSuite.failed_paths(report, discovered: [file], root: dir) }
      assert_raises(ArgumentError, &read)
      File.write(report, "{")
      assert_raises(ArgumentError, &read)
      [[], [row, row], [row.merge(file: "../a_test.rb")], [row.merge(status: "unknown")]].each do |rows|
        assert_invalid_report(dir, file, report, rows)
      end
      write_report(report, [row])
      assert_equal [file], read.call
      write_report(report, [row.merge(status: "worker_error")])
      assert_equal [file], read.call
      write_report(report, [row.merge(status: "pass", failures: 0)])
      assert_empty read.call
      assert_invalid_report(dir, file, report, [row.merge(status: "pass", failures: 0)], ["STALE LEDGER ENTRY a_test.rb"])
      write_report(report, [row])
      File.unlink(file)
      assert_raises(ArgumentError, &read)
    end
  end

  def write_report(report, rows, violations = [])
    File.write(report, JSON.generate(outcomes: rows, ledger_violations: violations))
  end

  def assert_invalid_report(dir, file, report, rows, violations = [])
    write_report(report, rows, violations)
    assert_raises(ArgumentError) do
      Operator::ContractSuite.failed_paths(report, discovered: [file], root: dir)
    end
  end

  def test_empty_failed_replay_cannot_leave_a_successful_or_stale_report
    Dir.mktmpdir do |dir|
      previous = File.join(dir, "previous.json")
      output = File.join(dir, "output.json")
      file = Operator::ContractSuite.new.files.first.delete_prefix("#{ROOT}/")
      write_report(previous, [{ file: file, status: "pass", runs: 1, assertions: 1, failures: 0 }])
      File.write(output, "old report")
      text, status = Shared::Subprocess.capture2e(RbConfig.ruby, File.join(ROOT, "test/run_all.rb"),
        "--failed-from", previous, "--json", output, timeout: 30)
      refute status.success?
      assert_includes text, "no new verification performed"
      result = JSON.parse(File.read(output))
      assert_empty result.fetch("outcomes")
      assert_equal ["no failed files selected; no new verification performed"], result.fetch("ledger_violations")
    end
  end

  def test_worker_fragments_require_exact_coverage_and_matching_exit
    Dir.mktmpdir do |dir|
      path = File.join(dir, "worker.json")
      expected = %w[test/a_test.rb test/b_test.rb]
      rows = expected.map { |file| { file: file, status: "pass", runs: 2, assertions: 3, failures: 0 } }
      status = Struct.new(:exitstatus)
      read = ->(exit_status) { Operator::ContractSuite.worker_outcomes(path, expected: expected, status: exit_status) }

      assert_equal [:worker_error, :worker_error], read.call(nil).map(&:status)
      File.write(path, '{"outcomes": [')
      assert_equal [:worker_error, :worker_error], read.call(status.new(0)).map(&:status)
      [[], [rows.first], [rows.first, rows.first], [rows.first, rows.last.merge(file: "test/c_test.rb")],
       [rows.first, rows.last.merge(status: "pass", assertions: 0)],
       [rows.first, rows.last.merge(status: "unknown")]].each do |bad|
        File.write(path, JSON.generate(outcomes: bad))
        assert_equal expected, read.call(status.new(0)).map(&:file)
        assert_equal [:worker_error, :worker_error], read.call(status.new(0)).map(&:status)
      end
      File.write(path, JSON.generate(outcomes: rows))
      assert_equal [:pass, :pass], read.call(status.new(0)).map(&:status)
      assert_equal [:worker_error, :worker_error], read.call(status.new(1)).map(&:status)
      File.write(path, JSON.generate(outcomes: [rows.first, rows.last.merge(status: "fail", failures: 1)]))
      assert_equal [:pass, :fail], read.call(status.new(1)).map(&:status)
      assert_equal [:worker_error, :worker_error], read.call(status.new(0)).map(&:status)
    end
  end

  # A worker reports its slice as JSON. The parent used to drop each red row's
  # text, so toolchain_gap? could not see the Ruby gate and the file arrived as
  # an unregistered red asking for a ledger entry the tree must never carry.
  def test_a_worker_fragment_keeps_the_toolchain_verdict
    Dir.mktmpdir do |dir|
      path = File.join(dir, "worker.json")
      expected = %w[test/rails_stack_contract_test.rb]
      output = "8 runs, 87 assertions, 1 failures, 0 errors, 0 skips\n" \
               "contract runner Ruby is older than the lint target.\n"
      rows = [{ file: expected.first, status: "fail", runs: 8, assertions: 87, failures: 1, output: output }]
      status = Struct.new(:exitstatus)
      File.write(path, JSON.generate(outcomes: rows))

      outcome = Operator::ContractSuite.worker_outcomes(path, expected: expected, status: status.new(1)).first
      assert_equal :fail, outcome.status
      assert Operator::ContractSuite.toolchain_gap?(outcome)
      assert_empty Operator::RedLedger.violations([outcome])
    end
  end

  def test_a_valid_nonzero_minitest_run_can_pass
    outcome = build_outcome("2 runs, 3 assertions, 0 failures, 0 errors, 0 skips\n")

    assert_equal :pass, outcome.status
    assert_equal 2, outcome.runs
    assert_equal 3, outcome.assertions
  end

  def test_a_zero_run_minitest_summary_is_not_a_pass
    outcome = build_outcome("0 runs, 0 assertions, 0 failures, 0 errors, 0 skips\n")

    assert_equal :fail, outcome.status
    assert_includes outcome.output, "Minitest reported zero runs"
  end

  def test_all_skipped_tests_are_not_a_pass
    outcome = build_outcome("2 runs, 0 assertions, 0 failures, 0 errors, 2 skips\n")
    assert_equal :fail, outcome.status
    assert_includes outcome.output, "Minitest reported no completed tests"
  end

  def test_zero_assertions_are_not_a_pass
    outcome = build_outcome("2 runs, 0 assertions, 0 failures, 0 errors, 0 skips\n")
    assert_equal :fail, outcome.status
    assert_includes outcome.output, "Minitest reported zero assertions"
  end

  def test_partial_skips_do_not_erase_completed_assertions
    outcome = build_outcome("3 runs, 2 assertions, 0 failures, 0 errors, 1 skips\n")
    assert_equal :pass, outcome.status
    assert_equal 2, outcome.assertions
  end

  def test_summary_without_optional_skip_count_can_pass
    outcome = build_outcome("2 runs, 3 assertions, 0 failures, 0 errors\n")
    assert_equal :pass, outcome.status
  end

  def test_exit_zero_without_a_minitest_summary_is_not_a_pass
    outcome = build_outcome("loader exited without running tests\n")

    assert_equal :fail, outcome.status
    assert_includes outcome.output, "missing valid Minitest summary"
  end

  def test_failure_summary_cannot_pass_even_if_the_process_exits_zero
    outcome = build_outcome("1 runs, 1 assertions, 1 failures, 0 errors, 0 skips\n")

    assert_equal :fail, outcome.status
    assert_includes outcome.output, "Minitest reported 1 failures and 0 errors"
  end

end
