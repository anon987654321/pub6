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
    @evidence = evidence.is_a?(Hash) ? evidence.transform_keys(&:to_s) : {}
  end

  # Returns a result hash with :status and supporting detail.
  def evaluate
    return refused("empty task") if @task.strip.empty?

    claims = completion_claims
    results = [
      check_anti_simulation(claims),
      check_scope_presence,
      check_evidence_for_claims(claims)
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

  def completion_claims
    Array(@evidence["claims"]).grep(Hash).filter_map do |row|
      claim = row.transform_keys(&:to_s)
      claim if claim["kind"].to_s == "completion"
    end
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

  def check_evidence_for_claims(claims)
    return evidence_result("INCONCLUSIVE", "No completion claims supplied", []) if claims.empty?

    by_status = claims.group_by { |claim| receipt_status(claim) }
    failed = by_status[:failed]
    return evidence_result("FAIL", "A command cited for completion exited unsuccessfully", failed) if failed

    return evidence_result("INCONCLUSIVE", "Claims must be an array of typed objects", []) unless valid_claims?

    incomplete = by_status[:incomplete]
    if incomplete
      evidence_result("INCONCLUSIVE", "Completion claims need claim text, an evidence ID, an integer exit status and command output", incomplete)
    end
  end

  def valid_claims?
    rows = @evidence["claims"]
    rows.is_a?(Array) && rows.all? do |row|
      next false unless row.is_a?(Hash)

      kind = row.transform_keys(&:to_s)["kind"]
      (kind.is_a?(String) || kind.is_a?(Symbol)) && !kind.to_s.strip.empty?
    end
  end

  def receipt_status(claim)
    commands = @evidence["commands"]
    id = claim["evidence_id"]
    return :incomplete unless commands.is_a?(Hash) && !id.to_s.strip.empty?

    command = commands[id] || commands[id.to_s]
    return :incomplete unless command.is_a?(Hash)

    receipt = command.transform_keys(&:to_s)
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
