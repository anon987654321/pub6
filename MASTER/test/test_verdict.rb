# frozen_string_literal: true

require_relative "helper"

class TestVerdict < Minitest::Test
  def ledger
    Master::Ledger.new
  end

  def test_observed_completion_passes_but_hypothetical_completion_fails
    led = ledger
    led.record(tool: "read", target: "a.rb", ok: true)
    result = Master::Verdict.judge("Read a.rb.\n\nstatus: PASS", led, scope: "a.rb")
    assert_equal "PASS", result.status
    assert_match(/supported by r1/, result.reason)

    result = Master::Verdict.judge("This would fix it.\n\nstatus: PASS", led, scope: "a.rb")
    assert_equal "FAIL", result.status
    assert_equal "ANTI_SIMULATION: hypothetical language in a completion claim: would", result.reason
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
    led.record_integration_review(led.writes, "integration: unread")
    assert_equal %w[a.rb b.rb], led.unreviewed_changes.map(&:target)
    led.record(tool: "read", target: "a.rb", ok: true, before: "b")
    led.record_integration_review(led.writes, "integration: existing owner")
    assert_equal ["b.rb"], led.unreviewed_changes.map(&:target)
    led.record(tool: "read", target: "b.rb", ok: true, before: "y")
    led.record_integration_review(led.unreviewed_changes, "integration: existing owner")
    assert_empty led.unreviewed_changes
    led.record(tool: "edit", target: "a.rb", ok: true, before: "b", after: "c")
    assert_equal ["a.rb"], led.unreviewed_changes.map(&:target)
  end

  def test_later_read_of_old_content_does_not_authorize_review
    led = ledger
    led.record(tool: "read", target: "a.rb", ok: true, before: "a")
    led.record(tool: "edit", target: "a.rb", ok: true, before: "a", after: "b")
    old = led.writes.last
    led.record(tool: "read", target: "a.rb", ok: true, before: "b")
    led.record(tool: "edit", target: "a.rb", ok: true, before: "b", after: "c")
    led.record_integration_review([old], "integration: stale")
    assert_equal ["a.rb"], led.unreviewed_changes.map(&:target)
    assert_match(/original or final read/, led.integration_gap)
    led.record(tool: "read", target: "a.rb", ok: true, before: "c")
    led.record_integration_review(led.latest_writes, "integration: original owner")
    assert_nil led.integration_gap
  end

  def test_closing_verification_resolves_only_a_runtime_typed_gap
    led = ledger
    led.record(tool: "read", target: "a.rb", ok: true, before: "a")
    led.record(tool: "edit", target: "a.rb", ok: true, before: "a", after: "b")
    led.record(tool: "read", target: "a.rb", ok: true, before: "b")
    led.record_integration_review(led.latest_writes, "integration: existing owner")
    pending = Master::Verdict.judge("Changed.\nstatus: PASS", led, scope: "a.rb")
    assert_equal :verification_pending, pending.cause
    assert Master::Verdict.closing_test_resolves?(pending, true)
    refute Master::Verdict.closing_test_resolves?(pending, false)
    imitation = Master::Result.new(status: "INCONCLUSIVE", reason: pending.reason)
    refute Master::Verdict.closing_test_resolves?(imitation, true)
  end

  def test_repair_verdict_does_not_invoke_costly_review_before_verification
    remaining = Struct.new(:findings, :skipped).new([], {})
    inputs = { changed: [], verified: false, remaining: remaining, outcomes: [],
               stop_reason: nil, architecture: {}, unadmitted: [], evidence: ledger,
               perception: -> { flunk "perception invoked before verification" },
               council: -> { flunk "council invoked before verification" } }
    verdict = Master::Verdict.repair(**inputs)
    assert_equal "INCONCLUSIVE", verdict.status
    assert_equal :verification_failed, verdict.cause

    calls = []
    inputs.merge!(verified: true, perception: -> { calls << :perception; [] },
                  council: -> { calls << :council; nil })
    assert_equal "PASS", Master::Verdict.repair(**inputs).status
    assert_equal %i[perception council], calls
  end

  def test_recorded_critique_stays_visible_when_mechanical_floors_fail
    remaining = Struct.new(:findings, :skipped).new([1], {})
    inputs = { changed: ["a.rb"], verified: true, remaining: remaining, outcomes: [],
               stop_reason: nil, architecture: {}, unadmitted: [], evidence: ledger,
               perception: -> { flunk "perception invoked before the findings floor" },
               council: -> { flunk "council invoked before the findings floor" },
               critique: -> { "council patch not accepted: Architect: REJECT — hides parse errors" } }
    verdict = Master::Verdict.repair(**inputs)
    assert_equal "FAIL", verdict.status
    assert_equal "1 findings remain; pass critique raised: council patch not accepted: " \
                 "Architect: REJECT — hides parse errors", verdict.reason
  end

  def test_non_pass_statuses_pass_through
    %w[FAIL INCONCLUSIVE REFUSED].each do |status|
      result = Master::Verdict.judge("status: #{status}", ledger, scope: "lib")
      assert_equal status, result.status
    end
  end

  def test_declared_gap_blocks_pass_even_with_successful_observation
    led = ledger
    led.record(tool: "read", target: "a.rb", ok: true, before: "a")
    reply = "evidence-gap: REACH keyboard test missing\nEvidence-gap: AUTH autofill unobserved\n\nstatus: PASS"
    result = Master::Verdict.judge(reply, led, scope: "a.rb")
    assert_equal "INCONCLUSIVE", result.status
    assert_includes result.reason, "REACH keyboard test missing"
    assert_includes result.reason, "AUTH autofill unobserved"
  end

  def test_empty_gap_declaration_is_not_ignored
    result = Master::Verdict.judge("evidence-gap:\nstatus: PASS", ledger, scope: "a.rb")
    assert_equal "INCONCLUSIVE", result.status
    assert_includes result.reason, "unspecified evidence gap"
  end

  def test_conflicting_or_nonfinal_status_cannot_pass
    led = ledger
    led.record(tool: "read", target: "a.rb", ok: true)
    ["status: PASS\nstatus: FAIL", "status: PASS\nunresolved work",
     "status: PASS but tests failed", "status:\nPASS"].each do |reply|
      assert_equal "INCONCLUSIVE", Master::Verdict.judge(reply, led, scope: "a.rb").status
    end
  end

  def test_missing_status_line_is_inconclusive
    result = Master::Verdict.judge("Done without a status line", ledger, scope: "lib")
    assert_equal "INCONCLUSIVE", result.status
  end
end
