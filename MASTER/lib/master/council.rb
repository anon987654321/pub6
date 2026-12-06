# frozen_string_literal: true

require "json"

module Master
  # Candidate qualification is a model judgment, not execution evidence.
  module Council
    DECISIONS = %w[KEEP REJECT INCONCLUSIVE].freeze

    module_function

    def candidates(proposals)
      proposals.flat_map do |role, ideas|
        ideas.map { |idea| { role: role, proposal: idea } }
      end.each_with_index.to_h { |candidate, i| ["c#{i + 1}", candidate] }
    end

    def parse_votes(text, ids)
      votes = JSON.parse(text)
      unless votes.is_a?(Hash) && votes.keys.sort == ids.sort && votes.values.all? { |vote| valid_vote?(vote) }
        raise Provider::Error, "council ballot must cover every candidate with a decision and reason"
      end

      votes
    rescue JSON::ParserError
      raise Provider::Error, "invalid council ballot JSON"
    end

    def valid_vote?(vote)
      vote.is_a?(Hash) && DECISIONS.include?(vote["decision"]) &&
        vote["reason"].is_a?(String) && !vote["reason"].strip.empty?
    end

    # Two affirmative votes and no explicit veto. Abstention is not consent.
    def shortlist(candidates, ballots)
      candidates.keys.select do |id|
        decisions = ballots.values.map { |votes| votes.fetch(id).fetch("decision") }
        decisions.count("KEEP") >= 2 && !decisions.include?("REJECT")
      end
    end

    def ballot_prompt(ids)
      "Vote on every candidate (#{ids.join(', ')}). Return only a JSON object keyed by candidate ID. " \
        'Each value must have "decision": "KEEP", "REJECT", or "INCONCLUSIVE", and a specific "reason". ' \
        "Reject regressions or redundant complexity; mark missing evidence inconclusive. " \
        "Do not claim tests, visual approval or independent verification."
    end
  end
end
