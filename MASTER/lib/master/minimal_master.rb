# frozen_string_literal: true

module Master
  # Checks a completion claim against the receipts it cites. The model states
  # what happened; this class decides whether the statement is evidence-shaped.
  class MinimalMaster
    HYPOTHETICAL = /\b(would|could|might|should|will|shall|plan|intend|expect|hope|probably|likely|perhaps|maybe)\b/i

    def initialize(task:, evidence:)
      @task = task
      @claims = Array(evidence[:claims])
      @commands = evidence[:commands] || {}
    end

    def evaluate
      claim = @claims.first
      return verdict("FAIL", "TRUTHFUL_STATUS", "no completion claim to check") unless claim

      text = claim[:text].to_s
      if (word = text[HYPOTHETICAL])
        return verdict("FAIL", "ANTI_SIMULATION", "hypothetical language in a completion claim: #{word}")
      end
      return verdict("FAIL", "TRUTHFUL_STATUS", "claim cites no evidence") unless claim[:evidence_id]
      unless @commands.key?(claim[:evidence_id])
        return verdict("FAIL", "TRUTHFUL_STATUS", "claim cites unknown evidence #{claim[:evidence_id]}")
      end

      verdict("PASS", "TRUTHFUL_STATUS", "claim is supported by #{claim[:evidence_id]}")
    end

    private

    def verdict(status, rule, detail) = { status: status, rule: rule, detail: detail }
  end
end
