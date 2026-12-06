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

  def test_patch_requires_original_and_final_reads_even_with_passing_check
    led = ledger
    led.record(tool: "edit", target: "a.rb", ok: true, before: "a", after: "b")
    led.record(tool: "run", target: "ruby -c a.rb", ok: true, exit: 0)
    result = Master::Verdict.judge("Changed.\n\nstatus: PASS", led, scope: "a.rb")
    assert_equal "INCONCLUSIVE", result.status
    assert_match(/SEAMLESS_INTEGRATION/, result.reason)
  end

  def test_read_evidence_is_bound_to_content_and_order
    led = ledger
    led.record(tool: "read", target: "a.rb", ok: true, before: "a")
    led.record(tool: "edit", target: "a.rb", ok: true, before: "a", after: "b")
    led.record(tool: "read", target: "a.rb", ok: true, before: "b")
    assert_empty led.unread_changes
    led.record(tool: "edit", target: "a.rb", ok: true, before: "b", after: "c")
    assert_equal ["a.rb"], led.unread_changes
    led.record(tool: "read", target: "a.rb", ok: true, before: "b")
    assert_equal ["a.rb"], led.unread_changes
    led.record(tool: "read", target: "a.rb", ok: true, before: "c")
    assert_empty led.unread_changes
  end

  def test_new_file_requires_only_a_final_read
    led = ledger
    led.record(tool: "write", target: "new.rb", ok: true, after: "a")
    assert_equal ["new.rb"], led.unread_changes
    led.record(tool: "read", target: "new.rb", ok: true, before: "a")
    assert_empty led.unread_changes
  end

  def test_review_is_bound_to_each_artifact_and_final_content
    led = ledger
    led.record(tool: "edit", target: "a.rb", ok: true, before: "a", after: "b")
    led.record(tool: "edit", target: "b.rb", ok: true, before: "x", after: "y")
    led.record_integration_review([led.writes.first], "integration: existing owner")
    assert_equal ["b.rb"], led.unreviewed_changes.map(&:target)
    led.record_integration_review(led.unreviewed_changes, "integration: existing owner")
    assert_empty led.unreviewed_changes
    led.record(tool: "edit", target: "a.rb", ok: true, before: "b", after: "c")
    assert_equal ["a.rb"], led.unreviewed_changes.map(&:target)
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
