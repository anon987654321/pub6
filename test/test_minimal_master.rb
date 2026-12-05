# frozen_string_literal: true

require "minitest/autorun"
require "json"
require "open3"
require "rbconfig"
require "tmpdir"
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

  def test_cli_refuses_a_missing_task
    assert_cli_verdict("REFUSED")
    assert_cli_verdict("REFUSED", "--task", " ")
  end

  def test_cli_refuses_invalid_arguments
    assert_cli_verdict("REFUSED", "--unknown")
    assert_cli_verdict("REFUSED", "--task")
    assert_cli_verdict("REFUSED", "--task", "Scope: lib/foo.rb.", "extra")
  end

  def test_cli_reports_unreadable_evidence_as_inconclusive
    Dir.mktmpdir do |dir|
      result = assert_cli_verdict("INCONCLUSIVE", "--task", "Scope: lib/foo.rb.",
                                  "--evidence", File.join(dir, "missing.json"))
      assert_equal "Evidence file could not be read", result.fetch("detail")
    end
  end

  def test_cli_reports_invalid_json_without_echoing_evidence
    Dir.mktmpdir do |dir|
      evidence = File.join(dir, "evidence.json")
      File.write(evidence, '{"private-fixture":')

      result = assert_cli_verdict("INCONCLUSIVE", "--task", "Scope: lib/foo.rb.", "--evidence", evidence)
      assert_equal "Evidence must contain valid JSON", result.fetch("detail")
      refute_includes JSON.generate(result), "private-fixture"
    end
  end

  def test_cli_reports_invalid_evidence_encoding_as_inconclusive
    Dir.mktmpdir do |dir|
      evidence = File.join(dir, "evidence.json")
      File.binwrite(evidence, "{\"claims\":[{\"kind\":\"completion\",\"text\":\"\xFF\"}]}")

      result = assert_cli_verdict("INCONCLUSIVE", "--task", "Scope: lib/foo.rb.", "--evidence", evidence)
      assert_equal "Evidence must contain valid JSON", result.fetch("detail")
    end
  end

  def test_cli_rejects_conflicting_exit_fields
    evidence = <<~JSON
      {
        "claims": [{"kind":"completion","text":"The tests passed","evidence_id":"tests"}],
        "commands": {"tests":{"exit":1,"exit":0,"output":"All tests passed"}}
      }
    JSON

    assert_ambiguous_evidence(evidence)
  end

  def test_cli_rejects_duplicate_receipt_ids
    evidence = <<~JSON
      {
        "claims": [{"kind":"completion","text":"The tests passed","evidence_id":"tests"}],
        "commands": {
          "tests":{"exit":1,"output":"A test failed"},
          "tests":{"exit":0,"output":"All tests passed"}
        }
      }
    JSON

    assert_ambiguous_evidence(evidence)
  end

  def test_fix_selectors_declare_scope
    evidence = {
      claims: [{ kind: "completion", text: "Tests passed", evidence_id: "cmd1" }],
      commands: { "cmd1" => { exit: 0, output: "ok" } }
    }

    ["/fix MASTER OPENBSD STUDIO BIZ", "/fix RAILS"].each do |task|
      assert_equal "PASS", MinimalMaster.new(task:, evidence:).evaluate[:status]
    end
    ["/fix", "/fix UNKNOWN", "Scope:", "microscope: foo"].each do |task|
      assert_equal "INCONCLUSIVE", MinimalMaster.new(task:, evidence:).evaluate[:status]
    end
  end

  def test_malformed_claims_do_not_disappear
    claim = { kind: "completion", text: "Tests passed", evidence_id: "cmd1" }
    commands = { "cmd1" => { exit: 0, output: "ok" } }

    [nil, {}, { kind: "" }, 42].each do |bad|
      evidence = { claims: [claim, bad], commands: }
      result = MinimalMaster.new(task: "Scope: MASTER", evidence:).evaluate
      assert_equal "INCONCLUSIVE", result[:status]
    end

    commands["cmd1"][:exit] = 1
    evidence = { claims: [claim, nil], commands: }
    assert_equal "FAIL", MinimalMaster.new(task: "Scope: MASTER", evidence:).evaluate[:status]
  end

  def test_ruby_receipt_fields_cannot_collide_after_normalization
    result = check_receipt("exit" => 1, exit: 0, output: "Tests passed")

    assert_equal "INCONCLUSIVE", result[:status]
  end

  def test_ruby_command_ids_cannot_collide_after_normalization
    result = check_ruby_evidence(
      commands: { "tests" => { exit: 0, output: "Tests passed" },
                  tests: { exit: 1, output: "A test failed" } }
    )

    assert_equal "INCONCLUSIVE", result[:status]
  end

  def test_ruby_claim_fields_cannot_hide_a_completion
    ambiguous = { kind: "completion", "kind" => "note", text: "A second check passed", evidence_id: "other" }
    result = check_ruby_evidence(extra_claims: [ambiguous])

    assert_equal "INCONCLUSIVE", result[:status]
  end

  def test_ruby_evidence_fields_cannot_collide_at_the_root
    claim = { kind: "completion", text: "Tests passed", evidence_id: "tests" }
    evidence = { "claims" => [], claims: [claim], commands: { "tests" => { exit: 0, output: "ok" } } }

    assert_equal "INCONCLUSIVE", MinimalMaster.new(task: "Scope: MASTER", evidence:).evaluate[:status]
  end

  def test_ruby_symbol_command_id_can_be_cited_by_string
    result = check_ruby_evidence(commands: { tests: { exit: 0, output: "Tests passed" } })

    assert_equal "PASS", result[:status]
  end

  private

  def check_ruby_evidence(extra_claims: [], commands: { "tests" => { exit: 0, output: "Tests passed" } })
    claim = { kind: "completion", text: "Tests passed", evidence_id: "tests" }
    evidence = { claims: [claim, *extra_claims], commands: }
    MinimalMaster.new(task: "Scope: MASTER", evidence:).evaluate
  end

  def assert_ambiguous_evidence(evidence)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "evidence.json")
      File.write(path, evidence)

      result = assert_cli_verdict("INCONCLUSIVE", "--task", "/fix MASTER RAILS OPENBSD STUDIO BIZ",
                                  "--evidence", path)
      assert_equal "Evidence must contain valid JSON", result.fetch("detail")
    end
  end

  def assert_cli_verdict(expected, *arguments)
    cli = File.expand_path("../bin/check", __dir__)
    stdout, stderr, status = Open3.capture3(RbConfig.ruby, cli, *arguments)
    assert_empty stderr
    assert_equal 1, status.exitstatus
    result = JSON.parse(stdout)
    assert_equal expected, result.fetch("status")
    result
  end

  def check_receipt(receipt)
    claims = [{ "kind" => "completion", "text" => "The tests passed", "evidence_id" => "cmd1" }]
    evidence = { "claims" => claims, "commands" => { "cmd1" => receipt } }
    MinimalMaster.new(task: "Scope: lib/foo.rb.", evidence:).evaluate
  end
end
