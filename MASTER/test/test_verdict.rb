# frozen_string_literal: true

require_relative "helper"

class TestVerdict < Minitest::Test
  def ledger
    Master::Ledger.new
  end

  def test_pass_with_empty_ledger_is_inconclusive
    result = Master::Verdict.judge("All good.\n\nstatus: PASS", ledger, scope: "lib")
    assert_equal "INCONCLUSIVE", result.status
    assert_match(/without a successful observation/, result.reason)
  end

  def test_pass_with_only_failed_receipt_is_inconclusive
    led = ledger
    led.record(tool: "read", target: "missing.rb", ok: false)
    result = Master::Verdict.judge("Read it.\n\nstatus: PASS", led, scope: "lib")
    assert_equal "INCONCLUSIVE", result.status
  end

  def test_non_pass_statuses_pass_through
    %w[FAIL INCONCLUSIVE REFUSED].each do |status|
      result = Master::Verdict.judge("status: #{status}", ledger, scope: "lib")
      assert_equal status, result.status
    end
  end

  def test_missing_status_line_is_inconclusive
    result = Master::Verdict.judge("Done without a status line", ledger, scope: "lib")
    assert_equal "INCONCLUSIVE", result.status
  end
end
