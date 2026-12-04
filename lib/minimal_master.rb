# frozen_string_literal: true

require "yaml"
require "json"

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

  def check_anti_simulation
    claims = Array(@evidence[:claims])
    simulated = claims.select do |c|
      text = c[:text] || c["text"]
      kind = c[:kind] || c["kind"]
      kind.to_s == "completion" && text.to_s.match?(/\b(will|would|could|might)\b/i)
    end
    return nil if simulated.empty?

    {
      status: "FAIL",
      rule: "anti_simulation",
      detail: "Completion claims must not use future or hypothetical language",
      examples: simulated.map { |c| c[:text] || c["text"] }
    }
  end

  def check_evidence_for_claims
    claims = Array(@evidence[:claims]).select { |c| (c[:kind] || c["kind"]).to_s == "completion" }
    commands = @evidence[:commands] || {}
    missing = claims.reject do |c|
      id = c[:evidence_id] || c["evidence_id"]
      id && commands[id] || commands[id.to_s]
    end
    return nil if missing.empty?

    {
      status: "INCONCLUSIVE",
      rule: "truthful_status",
      detail: "Completion claims lack corresponding command or receipt evidence",
      claims: missing.map { |c| c[:text] || c["text"] }
    }
  end

  def check_scope_presence
    return nil if @task.match?(/scope\s*:|files\s*:|paths\s*:/i)

    {
      status: "INCONCLUSIVE",
      rule: "scope_is_contract",
      detail: "Task does not declare scope; preservation risk is higher"
    }
  end

  def refused(reason)
    { status: "REFUSED", rule: "refuse_rather_than_invent", detail: reason }
  end
end
