# frozen_string_literal: true

require "yaml"

# Optional light enforcement for MASTER v6.
# The constitution remains valid if this file does not exist.
# The checker evaluates the receipts supplied with completion claims.

class MinimalMaster
  ConstitutionPath = File.expand_path("../constitution.yml", __dir__)
  Status = %w[PASS FAIL INCONCLUSIVE REFUSED].freeze

  def self.constitution
    YAML.safe_load_file(ConstitutionPath)
  end

  def initialize(task:, evidence: {})
    @task = task.to_s
    @evidence = normalize_fields(evidence.is_a?(Hash) ? evidence : {})
  end

  # Returns a result hash with :status and supporting detail.
  def evaluate
    return refused("empty task") if @task.strip.empty?
    return evidence_result("INCONCLUSIVE", "Evidence has duplicate field names", []) unless @evidence

    rows = claim_rows
    claims = rows.compact.select { |claim| claim["kind"].to_s == "completion" }
    results = [
      check_anti_simulation(claims),
      check_scope_presence,
      check_evidence_for_claims(claims, rows:)
    ].compact

    hard = results.find { |r| r[:status] == "REFUSED" || r[:status] == "FAIL" }
    return hard if hard

    soft = results.find { |r| r[:status] == "INCONCLUSIVE" }
    return soft if soft

    {
      status: "PASS",
      summary: "Each supplied completion claim has a successful command receipt with output",
      evidence_keys: @evidence.keys
    }
  end

  private

  def normalize_fields(fields)
    return unless fields.is_a?(Hash)

    normalized = fields.transform_keys(&:to_s)
    normalized if normalized.size == fields.size
  end

  def claim_rows
    rows = @evidence["claims"]
    rows.is_a?(Array) ? rows.map { |row| normalize_fields(row) } : []
  end

  def check_anti_simulation(claims)
    simulated = claims.select { |claim| claim["text"].to_s.match?(/\b(will|would|could|might)\b/i) }
    return nil if simulated.empty?

    {
      status: "FAIL",
      rule: "anti_simulation",
      detail: "Completion claims must not use future or hypothetical language",
      examples: simulated.map { |claim| claim["text"] }
    }
  end

  def check_evidence_for_claims(claims, rows:)
    return evidence_result("INCONCLUSIVE", "No completion claims supplied", []) if claims.empty?

    commands = normalize_fields(@evidence["commands"])
    by_status = claims.group_by { |claim| receipt_status(claim, commands) }
    failed = by_status[:failed]
    return evidence_result("FAIL", "A command cited for completion exited unsuccessfully", failed) if failed

    return evidence_result("INCONCLUSIVE", "Claims must be typed objects with unique fields", []) unless valid_claims?(rows)

    incomplete = by_status[:incomplete]
    if incomplete
      evidence_result("INCONCLUSIVE", "Completion claims need claim text, an evidence ID, an integer exit status and command output", incomplete)
    end
  end

  def valid_claims?(rows)
    rows.all? do |row|
      kind = row&.fetch("kind", nil)
      (kind.is_a?(String) || kind.is_a?(Symbol)) && !kind.to_s.strip.empty?
    end
  end

  def receipt_status(claim, commands)
    id = claim["evidence_id"].to_s
    return :incomplete if id.strip.empty?

    receipt = normalize_fields(commands&.fetch(id, nil))
    return :incomplete unless receipt

    status = receipt["exit"]
    return :incomplete unless status.is_a?(Integer)
    return :failed unless status.zero?

    text, output = claim["text"], receipt["output"]
    return :incomplete unless text.is_a?(String) && !text.strip.empty?
    return :incomplete unless output.is_a?(String) && !output.strip.empty?

    :supported
  end

  def evidence_result(status, detail, claims)
    {
      status:,
      rule: "truthful_status",
      detail:,
      claims: claims.map { |claim| claim["text"] }
    }
  end

  def check_scope_presence
    return nil if @task.match?(/\b(?:scope|files|paths)[ \t]*:[ \t]*\S/i)

    # A domain selector declares intent, not proof of resolved source paths.
    domain = /MASTER|RAILS|OPENBSD|STUDIO|BIZ/i
    return nil if @task.match?(/\A\s*\/fix[ \t]+(?:#{domain})(?:[ \t]+(?:#{domain}))*\s*\z/)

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
