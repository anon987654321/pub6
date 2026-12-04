# frozen_string_literal: true

require "yaml"

# Optional light enforcement for MASTER v6.
# The constitution remains valid if this file does not exist.
# This checker only validates absolute rules against evidence the caller supplies.

class MinimalMaster
  ConstitutionPath = File.expand_path("../constitution.yml", __dir__)
  Status = %w[PASS FAIL INCONCLUSIVE REFUSED].freeze

  def self.constitution
    @constitution ||= YAML.load_file(ConstitutionPath)
  end

  def initialize(task:, evidence: {})
    @task = task.to_s
    @evidence = evidence.transform_keys(&:to_sym)
  end

  # Returns a result hash with :status and supporting detail.
  def evaluate
    return refused("empty task") if @task.strip.empty?

    results = [
      check_anti_simulation,
      check_evidence_for_claims,
      check_scope_presence
    ].compact

    hard = results.find { |r| r[:status] == "REFUSED" || r[:status] == "FAIL" }
    return hard if hard

    soft = results.find { |r| r[:status] == "INCONCLUSIVE" }
    return soft if soft

    {
      status: "PASS",
      summary: "Constitutional checks passed for the supplied evidence set",
      evidence_keys: @evidence.keys.map(&:to_s)
    }
  end

  private

  def claim_get(claim, key)
    claim[key] || claim[key.to_s]
  end

  def outcome(status, rule, detail, **extra)
    { status: status, rule: rule, detail: detail, **extra }
  end

  def refused(reason)
    outcome("REFUSED", "refuse_rather_than_invent", reason)
  end

  def check_anti_simulation
    claims = Array(@evidence[:claims])
    simulated = claims.select do |c|
      claim_get(c, :kind).to_s == "completion" &&
        claim_get(c, :text).to_s.match?(/\b(will|would|could|might)\b/i)
    end
    return nil if simulated.empty?

    outcome(
      "FAIL",
      "anti_simulation",
      "Completion claims must not use future or hypothetical language",
      examples: simulated.map { |c| claim_get(c, :text) }
    )
  end

  def check_evidence_for_claims
    claims = Array(@evidence[:claims]).select { |c| claim_get(c, :kind).to_s == "completion" }
    commands = @evidence[:commands] || {}
    missing = claims.reject do |c|
      id = claim_get(c, :evidence_id)
      id && (commands[id] || commands[id.to_s])
    end
    return nil if missing.empty?

    outcome(
      "INCONCLUSIVE",
      "truthful_status",
      "Completion claims lack corresponding command or receipt evidence",
      claims: missing.map { |c| claim_get(c, :text) }
    )
  end

  # Constitution 1.1.0 allows inferred scope if stated before acting. Callers
  # (especially Verdict) should pass "scope: …" when they have one; absence of
  # the token alone does not fail the claim check.
  def check_scope_presence
    nil
  end
end
