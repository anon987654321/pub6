# frozen_string_literal: true

require "minitest/autorun"
require_relative "../lib/minimal_master"

class TestMinimalMaster < Minitest::Test
  def test_empty_task_is_refused
    result = MinimalMaster.new(task: "", evidence: {}).evaluate
    assert_equal "REFUSED", result[:status]
  end

  def test_scope_token_optional_when_no_completion_claims
    result = MinimalMaster.new(task: "Fix the flaky test", evidence: {}).evaluate
    assert_equal "PASS", result[:status]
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

  def test_string_keys_on_claims_are_accepted
    result = MinimalMaster.new(
      task: "scope: lib/x.rb",
      evidence: {
        claims: [{ "kind" => "completion", "text" => "done", "evidence_id" => "r1" }],
        commands: { "r1" => { "exit" => 0 } }
      }
    ).evaluate
    assert_equal "PASS", result[:status]
  end

  def test_constitution_loads
    refute_nil MinimalMaster.constitution
    assert_equal "MASTER", MinimalMaster.constitution.dig("identity", "name")
  end
end
