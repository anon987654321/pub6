# frozen_string_literal: true

require_relative "helper"

class TestRetryPolicy < Minitest::Test
  def test_transport_conditions_are_transient
    ["HTTP 503", "connection reset by peer", "request timed out", "SocketError"].each do |message|
      assert Master::RetryPolicy.transient?(message), message
    end
  end

  def test_credentials_and_context_are_permanent
    ["invalid api key", "HTTP 401 unauthorized", "context overflow", "model not found"].each do |message|
      assert Master::RetryPolicy.permanent?(message), message
      refute Master::RetryPolicy.decide(attempt: 1, message: message).retry?, message
    end
  end

  def test_backoff_grows_and_is_capped
    assert_in_delta 0.5, Master::RetryPolicy.delay(1), 1e-9
    assert_in_delta 1.0, Master::RetryPolicy.delay(2), 1e-9
    assert_in_delta 2.0, Master::RetryPolicy.delay(3), 1e-9
    assert_in_delta 8.0, Master::RetryPolicy.delay(20), 1e-9
  end

  def test_attempt_ceiling_stops_retries
    decision = Master::RetryPolicy.decide(attempt: 4, message: "HTTP 503", max_attempts: 3)
    refute decision.retry?
    assert_equal "exhausted", decision.reason
  end

  def test_unclassified_message_is_not_retried
    decision = Master::RetryPolicy.decide(attempt: 1, message: "something else")
    refute decision.retry?
    assert_equal "unclassified", decision.reason
  end

  def test_wait_sleeps_only_for_a_positive_delay
    slept = []
    Master::RetryPolicy.wait(0.0, sleeper: ->(seconds) { slept << seconds })
    Master::RetryPolicy.wait(0.5, sleeper: ->(seconds) { slept << seconds })
    assert_equal [0.5], slept
  end
end

class TestStaleOwnership < Minitest::Test
  def state(updated) = { "updated" => updated, "phase" => "repair" }

  def test_fresh_held_lease_is_not_stale
    result = Master::RepairJournal.ownership_from(held: true, state: state(Time.now.utc.iso8601), now: Time.now)
    refute result[:stale]
    assert_in_delta 0, result[:age_s], 2
  end

  def test_old_held_lease_is_a_stale_lead
    old = (Time.now - 3600).utc.iso8601
    result = Master::RepairJournal.ownership_from(held: true, state: state(old), now: Time.now)
    assert result[:stale]
    assert_operator result[:age_s], :>, 3500
  end

  def test_released_lease_is_never_stale
    result = Master::RepairJournal.ownership_from(held: false, state: state((Time.now - 3600).utc.iso8601), now: Time.now)
    refute result[:stale]
  end

  def test_unreadable_timestamp_is_not_stale
    result = Master::RepairJournal.ownership_from(held: true, state: state("not-a-time"), now: Time.now)
    refute result[:stale]
  end
end

class TestReceiptSummary < Minitest::Test
  def test_minitest_summary_is_parsed
    counts = Master::ReceiptSchema.summarize_tests("10 runs, 20 assertions, 0 failures, 0 errors, 2 skips\n")
    assert_equal({ runs: 10, assertions: 20, failures: 0, errors: 0, skips: 2 }, counts)
  end

  def test_rake_summary_is_parsed
    counts = Master::ReceiptSchema.summarize_tests("145 tests, 1629 assertions, 0 failures, 0 errors, 0 skips")
    assert_equal 145, counts.fetch(:runs)
    assert_equal 0, counts.fetch(:skips)
  end

  def test_missing_summary_is_empty
    assert_empty Master::ReceiptSchema.summarize_tests("no summary here")
  end

  def test_skipped_receipt_is_not_a_pass
    receipt = Master::Receipt.new(id: "r1", at: Time.now.utc.iso8601, tool: "run", target: "suite",
                                  ok: true, exit: 0, verification: "test_suite",
                                  output: "4 runs, 4 assertions, 0 failures, 0 errors, 1 skips")
    assert receipt.skipped?
  end
  # Master::Kernel shadows ::Kernel in this namespace; the default sleeper must
  # reach Ruby's own sleep or every bounded retry dies at the first wait.
  def test_the_default_sleeper_reaches_ruby_kernel
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    Master::RetryPolicy.wait(0.01)
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :>=, 0.005
  end
end

