# frozen_string_literal: true

require_relative "helper"

class TestCouncil < Minitest::Test
  def test_candidate_veto_and_missing_evidence
    candidates = Master::Council.candidates("architect" => ["first", "second", "third"])
    ballots = {
      "architect" => votes("KEEP", "KEEP", "KEEP"),
      "designer" => votes("KEEP", "KEEP", "INCONCLUSIVE"),
      "reliability" => votes("INCONCLUSIVE", "REJECT", "INCONCLUSIVE")
    }
    assert_equal ["c1"], Master::Council.shortlist(candidates, ballots)
  end

  def test_ballot_requires_complete_ids_and_specific_reasons
    valid = votes("KEEP", "INCONCLUSIVE", "REJECT")
    assert_equal valid, Master::Council.parse_votes(JSON.generate(valid), %w[c1 c2 c3])
    assert_raises(Master::Provider::Error) { Master::Council.parse_votes("{}", %w[c1]) }
    assert_raises(Master::Provider::Error) { Master::Council.parse_votes("not JSON", %w[c1]) }
    invalid = { "c1" => { "decision" => "KEEP", "reason" => "" } }
    assert_raises(Master::Provider::Error) { Master::Council.parse_votes(JSON.generate(invalid), %w[c1]) }
  end

  def votes(*decisions)
    decisions.each_with_index.to_h do |decision, i|
      ["c#{i + 1}", { "decision" => decision, "reason" => "fixture rationale #{i}" }]
    end
  end
end
