# frozen_string_literal: true

module Master
  # The durable handoffs a mission must record. A later phase never implies an
  # earlier one: a link that did not happen is named, not inferred from
  # whatever phase the mission happened to reach.
  #
  # Each mission type owns its chain. A repair hands a checkout from scope to
  # baseline to verification; a research mission hands an admitted source and
  # query to a retrieved response. The journal records phases; this module
  # decides which edges each type owes.
  module MissionChain
    # Journal-level handoffs only. `scope` is a fix-level detail: the journal
    # can record a mission that admitted files without resolving a tree.
    CHAINS = {
      "repair" => [%w[started admitted], %w[admitted baseline], %w[baseline verification],
                   %w[verification finished]],
      "research" => [%w[started admitted], %w[admitted retrieved], %w[retrieved finished]]
    }.freeze

    PROOF_EDGE = ->(state) { state["phase"] == "finished" && state["result_receipt"].to_s.empty? }

    # The chain must be prefix-complete. The first link that never happened
    # names the break; downstream links are not reported, because a link that
    # was never owed yet cannot be missing.
    def self.missing(state)
      visited = visited(state)
      gaps = []
      named = []
      chain(state).each do |from, to|
        next if before?(visited, from, to)

        gaps << "#{from}→#{to}" unless named.include?(from)
        named << to
      end
      gaps
    end

    # A later phase implies the record it depends on. Each rule is an
    # implication, so a mission that never owed an edge is not blamed.
    EDGES = {
      "repair" => {
        "link" => ->(state) { state.key?("files") && Array(state["files"]).empty? },
        "pass" => ->(state) { visited(state).include?("repair") && state["passes_started"].to_i.zero? },
        "proof" => PROOF_EDGE
      },
      "research" => { "proof" => PROOF_EDGE }
    }.freeze

    def self.missing_edges(state)
      edges(state).filter_map { |name, broken| name if broken.call(state) }
    end

    # A finished mission may claim PASS only when the whole chain is durable.
    # An INCONCLUSIVE mission owes nothing: it stopped where it said it did.
    def self.unsupported_claim(state)
      return nil unless state["status"] == "PASS"

      gaps = missing(state)
      gaps.empty? ? nil : gaps.join(", ")
    end

    # Where a resumed mission picked up: the phase its last interruption
    # abandoned, and the recovery action that named the break. Nil until the
    # mission has actually moved past that interruption.
    def self.resume_point(state)
      history = state["phase_history"]
      return nil unless history.is_a?(Array)

      index = history.rindex { |row| row.is_a?(Hash) && row["to"] == "interrupted" }
      return nil unless index
      return nil unless history[(index + 1)..].to_a.any? { |row| row.is_a?(Hash) && row["to"] == "resuming" }

      action = state["interruption_reason"].to_s
      { from: history[index]["from"], action: action.empty? ? "interrupted" : action }
    end

    def self.visited(state)
      history = state["phase_history"]
      return [] unless history.is_a?(Array)

      history.filter_map { |row| row["to"] if row.is_a?(Hash) }
    end

    def self.before?(visited, from, to)
      first = visited.index(from)
      last = visited.index(to)
      !first.nil? && !last.nil? && first < last
    end

    def self.chain(state) = CHAINS.fetch(state["mission_type"].to_s, CHAINS.fetch("repair"))

    def self.edges(state) = EDGES.fetch(state["mission_type"].to_s, EDGES.fetch("repair"))

    private_class_method :chain, :edges
  end
end
