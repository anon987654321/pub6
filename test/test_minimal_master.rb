# frozen_string_literal: true

require "minitest/autorun"
require_relative "../lib/minimal_master"

class TestMinimalMaster < Minitest::Test
  def test_empty_task_is_refused
    result = MinimalMaster.new(task: "", evidence: {}).evaluate
    assert_equal "REFUSED", result[:status]
  end

  def test_scope_missing_is_inconclusive
    result = MinimalMaster.new(task: "Fix the flaky test", evidence: {}).evaluate
    assert_equal "INCONCLUSIVE", result[:status]
    assert_equal "scope_is_contract", result[:rule]
  end

  def test_completion_without_evidence_is_inconclusive
    result = MinimalMaster.new(
      task: "Scope: app/models/user.rb. Add full_name.",
      evidence: {
        claims: [{ kind: "completion", text: "full_name added", evidence_id: "cmd1" }]
      }
    ).evaluate
    assert_equal "INCONCLUSIVE", result[:status]
    assert_equal "truthful_status", result[:rule]
  end

  def test_scope_alone_does_not_pass
    result = MinimalMaster.new(task: "Scope: lib/foo.rb.", evidence: {}).evaluate

    assert_equal "INCONCLUSIVE", result[:status]
    assert_equal "truthful_status", result[:rule]
  end

  def test_successful_command_without_a_completion_claim_is_inconclusive
    result = MinimalMaster.new(
      task: "Scope: lib/foo.rb.",
      evidence: { commands: { "cmd1" => { exit: 0, output: "All tests passed" } } }
    ).evaluate

    assert_equal "INCONCLUSIVE", result[:status]
  end

  def test_failed_command_contradicts_completion
    result = check_receipt("exit" => 1, "output" => "1 test failed")

    assert_equal "FAIL", result[:status]
    assert_equal "truthful_status", result[:rule]
    assert_equal ["The tests passed"], result[:claims]
  end

  def test_partial_and_malformed_receipts_are_inconclusive
    [
      true,
      { "output" => "All tests passed" },
      { "exit" => "0", "output" => "All tests passed" },
      { "exit" => 0 },
      { "exit" => 0, "output" => " \n" }
    ].each do |receipt|
      assert_equal "INCONCLUSIVE", check_receipt(receipt)[:status], receipt.inspect
    end
  end

  def test_failed_command_takes_precedence_over_missing_evidence
    claims = [
      { "kind" => "completion", "text" => "Files saved", "evidence_id" => "missing" },
      { "kind" => "completion", "text" => "The tests passed", "evidence_id" => "cmd1" }
    ]
    evidence = { "claims" => claims, "commands" => { "cmd1" => { "exit" => 1, "output" => "1 test failed" } } }

    assert_equal "FAIL", MinimalMaster.new(task: "Scope: lib/foo.rb.", evidence:).evaluate[:status]
  end

  def test_simulated_language_in_completion_fails
    result = MinimalMaster.new(
      task: "Scope: app/models/user.rb",
      evidence: {
        claims: [{ kind: "completion", text: "This will fix the bug", evidence_id: "cmd1" }],
        commands: { "cmd1" => { exit: 0, output: "ok" } }
      }
    ).evaluate
    assert_equal "FAIL", result[:status]
    assert_equal "anti_simulation", result[:rule]
  end

  def test_well_formed_evidence_passes
    result = MinimalMaster.new(
      task: "Scope: app/models/user.rb. Add full_name.",
      evidence: {
        claims: [{ kind: "completion", text: "full_name returns joined name", evidence_id: "cmd1" }],
        commands: { "cmd1" => { exit: 0, output: "\"Ada Lovelace\"" } }
      }
    ).evaluate
    assert_equal "PASS", result[:status]
  end

  def test_constitution_loads
    refute_nil MinimalMaster.constitution
    assert_equal "MASTER", MinimalMaster.constitution.dig("identity", "name")
  end

  def test_constitution_reads_are_independent
    first = MinimalMaster.constitution
    first.fetch("identity")["name"] = "changed"
    assert_equal "MASTER", MinimalMaster.constitution.dig("identity", "name")
  end

  private

  def check_receipt(receipt)
    claims = [{ "kind" => "completion", "text" => "The tests passed", "evidence_id" => "cmd1" }]
    evidence = { "claims" => claims, "commands" => { "cmd1" => receipt } }
    MinimalMaster.new(task: "Scope: lib/foo.rb.", evidence:).evaluate
  end
end
