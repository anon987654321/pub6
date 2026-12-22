# frozen_string_literal: true

require_relative "helper"

class TestStructuredOutput < Minitest::Test
  class Constitution
    def law_ids = %w[PRESERVE_FIRST TRUTHFUL_STATUS]
  end

  class Ledger
    Receipt = Struct.new(:id)
    def receipts = [Receipt.new("r1"), Receipt.new("r2")]
  end

  def test_valid_ballot_parses
    text = JSON.generate(decision: "KEEP", reason: "fixture rationale")
    assert_equal({ "decision" => "KEEP", "reason" => "fixture rationale" },
                 Master::StructuredOutput.parse(text, contract: "ballot"))
  end

  def test_duplicate_keys_are_rejected
    text = '{"decision":"KEEP","decision":"REJECT","reason":"dup"}'
    assert_raises(Master::StructuredOutput::DuplicateKey) do
      Master::StructuredOutput.parse(text, contract: "ballot")
    end
  end

  def test_fenced_json_is_accepted
    text = "```json\n{\"decision\":\"REJECT\",\"reason\":\"fixture\"}\n```\n"
    assert_equal "REJECT", Master::StructuredOutput.parse(text, contract: "ballot")["decision"]
  end

  def test_control_tokens_and_unexpected_fields_are_rejected
    assert_raises(Master::StructuredOutput::Invalid) do
      Master::StructuredOutput.parse('{"decision":"KEEP","reason":"<|im_start|>"}', contract: "ballot")
    end
    assert_raises(Master::StructuredOutput::Invalid) do
      Master::StructuredOutput.parse('{"decision":"KEEP","reason":"ok","verified":true}', contract: "ballot")
    end
  end

  def test_missing_fields_are_rejected
    assert_raises(Master::StructuredOutput::Invalid) do
      Master::StructuredOutput.parse('{"decision":"KEEP"}', contract: "ballot")
    end
  end

  def test_proposals_require_three_distinct_nonempty_ideas
    valid = %w[delete reuse correct]
    assert_equal valid, Master::StructuredOutput.validate!(valid, "proposal_set")
    assert_raises(Master::StructuredOutput::Invalid) { Master::StructuredOutput.validate!(%w[a b], "proposal_set") }
    assert_raises(Master::StructuredOutput::Invalid) { Master::StructuredOutput.validate!(%w[a a a], "proposal_set") }
  end

  def test_ballot_map_validates_each_vote
    data = { "c1" => { "decision" => "KEEP", "reason" => "yes" },
             "c2" => { "decision" => "REJECT", "reason" => "no" } }
    assert_equal data, Master::StructuredOutput.validate!(data, "ballot_map")
    assert_raises(Master::StructuredOutput::Invalid) do
      Master::StructuredOutput.validate!({ "c1" => { "decision" => "MAYBE", "reason" => "x" } }, "ballot_map")
    end
  end

  def test_acceptance_criteria_bind_criterion_to_a_real_check
    valid = { "criterion" => "the owner suite passes with the change", "check" => "test_run" }
    assert_equal valid, Master::StructuredOutput.validate!(valid, "acceptance_criteria")
    [{ "criterion" => "it works" }, { "check" => "test_run" }, { "criterion" => "it works", "check" => "vibes" },
     { "criterion" => "", "check" => "test_run" },
     { "criterion" => "it works", "check" => "test_run", "extra" => 1 }].each do |bad|
      assert_raises(Master::StructuredOutput::Invalid) { Master::StructuredOutput.validate!(bad, "acceptance_criteria") }
    end
    assert Master::StructuredOutput.valid?(valid, "acceptance_criteria")
    refute Master::StructuredOutput.valid?({ "criterion" => "it works" }, "acceptance_criteria")
  end

  def test_claim_list_distinguishes_observation_inference_recommendation
    claims = [{ "statement" => "the diff renames one helper", "kind" => "observation" },
              { "statement" => "callers now resolve both names", "kind" => "inference" },
              { "statement" => "keep the old name as an alias", "kind" => "recommendation" }]
    assert_equal claims, Master::StructuredOutput.validate!(claims, "claim_list")
    assert_equal claims, Master::StructuredOutput.parse(
      JSON.generate(decision: "KEEP", reason: "r", claims: claims,
                    acceptance: { criterion: "c", check: "law_check" }), contract: "ballot"
    ).fetch("claims")
    [[], ["a claim"], [{ "statement" => "x", "kind" => "certainty" }],
     [{ "statement" => "", "kind" => "observation" }], [{ "statement" => "x" }],
     [{ "statement" => "x", "kind" => "observation", "proof" => true }]].each do |bad|
      assert_raises(Master::StructuredOutput::Invalid) { Master::StructuredOutput.validate!(bad, "claim_list") }
    end
  end

  def test_multilingual_content_is_preserved
    data = { "c1" => { "critique" => "回答は明確です", "proposals" => ["削除する", "再利用する", "修正する"] } }
    assert_equal data, Master::StructuredOutput.validate!(data, "critique_exchange")
  end

  def test_law_citations_are_checked_against_the_constitution
    constitution = Constitution.new
    assert_equal({ "id" => "PRESERVE_FIRST" },
                 Master::StructuredOutput.validate!({ "id" => "PRESERVE_FIRST" }, "law_citation", constitution: constitution))
    assert_raises(Master::StructuredOutput::Invalid) do
      Master::StructuredOutput.validate!({ "id" => "INVENTED_LAW" }, "law_citation", constitution: constitution)
    end
  end

  def test_evidence_references_are_checked_against_observed_receipts
    ledger = Ledger.new
    assert_equal({ "receipt" => "r1" },
                 Master::StructuredOutput.validate!({ "receipt" => "r1" }, "evidence_ref", ledger: ledger))
    assert_raises(Master::StructuredOutput::Invalid) do
      Master::StructuredOutput.validate!({ "receipt" => "r9" }, "evidence_ref", ledger: ledger)
    end
  end

  def test_repair_attempts_are_bounded
    attempts = 0
    repaired = Master::StructuredOutput.with_repair('{"decision":"KEEP"}', contract: "ballot", attempts: 2) do |error, _|
      attempts += 1
      assert_kind_of Master::StructuredOutput::Invalid, error
      '{"decision":"KEEP","reason":"repaired"}'
    end
    assert_equal "repaired", repaired["reason"]
    assert_equal 1, attempts
  end
end
